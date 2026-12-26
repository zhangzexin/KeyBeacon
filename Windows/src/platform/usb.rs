//! Only PnP metadata. Neither opens HID handles nor registers for raw input.
use super::WM_SCAN;
use crate::detection::*;
use std::{
    sync::{
        atomic::{AtomicBool, Ordering},
        mpsc::{self, Receiver, Sender},
        Arc,
    },
    thread,
    time::{Duration, Instant},
};
use windows::{
    core::{GUID, PCWSTR},
    Win32::{
        Devices::{
            DeviceAndDriverInstallation::*,
            HumanInterfaceDevice::{GUID_DEVINTERFACE_KEYBOARD, GUID_DEVINTERFACE_MOUSE},
            Properties::*,
            Usb::GUID_DEVINTERFACE_USB_DEVICE,
        },
        Foundation::*,
        System::Threading::{GetCurrentThread, SetThreadPriority, THREAD_PRIORITY_BELOW_NORMAL},
        UI::WindowsAndMessaging::PostMessageW,
    },
};

unsafe fn string(node: u32, key: &DEVPROPKEY) -> Option<String> {
    let mut buf = [0u16; 512];
    let mut size = std::mem::size_of_val(&buf) as u32;
    let mut ty = DEVPROPTYPE::default();
    if CM_Get_DevNode_PropertyW(
        node,
        key,
        &mut ty,
        Some(buf.as_mut_ptr().cast()),
        &mut size,
        0,
    ) != CR_SUCCESS
    {
        return None;
    }
    let s = decode(&buf);
    (!s.is_empty()).then_some(s)
}
fn decode(words: &[u16]) -> String {
    String::from_utf16_lossy(&words[..words.iter().position(|&x| x == 0).unwrap_or(words.len())])
}

unsafe fn parent(path: PCWSTR, keyboard: bool) -> Result<Option<Device>, ()> {
    let mut buf = [0u16; 512];
    let mut size = std::mem::size_of_val(&buf) as u32;
    let mut ty = DEVPROPTYPE::default();
    if CM_Get_Device_Interface_PropertyW(
        path,
        &DEVPKEY_Device_InstanceId,
        &mut ty,
        Some(buf.as_mut_ptr().cast()),
        &mut size,
        0,
    ) != CR_SUCCESS
    {
        return Err(());
    }
    let mut node = 0;
    if CM_Locate_DevNodeW(&mut node, PCWSTR(buf.as_ptr()), CM_LOCATE_DEVNODE_NORMAL) != CR_SUCCESS {
        return Err(());
    }
    for _ in 0..16 {
        if CM_Get_Device_IDW(node, &mut buf, 0) != CR_SUCCESS {
            return Err(());
        }
        let id = decode(&buf).to_ascii_uppercase();
        if physical_usb(&id) {
            let name = string(node, &DEVPKEY_Device_BusReportedDeviceDesc)
                .or_else(|| string(node, &DEVPKEY_Device_FriendlyName))
                .unwrap_or_else(|| id.split('\\').nth(1).unwrap_or("USB").to_owned());
            return Ok(Some(Device { id, name, keyboard }));
        }
        // Non-USB and Bluetooth keyboards do not represent a USB KVM.
        if ["BTH", "ACPI\\", "ROOT\\", "HTREE\\"].iter().any(|prefix| id.starts_with(*prefix)) {
            break;
        }
        let mut next = 0;
        if CM_Get_Parent(&mut next, node, 0) != CR_SUCCESS {
            return Err(());
        }
        node = next;
    }
    Ok(None)
}

fn read_interfaces(
    mut size: impl FnMut(&mut u32) -> CONFIGRET,
    mut read: impl FnMut(&mut [u16]) -> CONFIGRET,
) -> Result<Vec<u16>, ()> {
    // Plug and Play may publish more interfaces between the two CM calls.
    // Bound the retries so a hot-plug storm cannot monopolize the worker.
    for _ in 0..3 {
        let mut count = 0;
        if size(&mut count) != CR_SUCCESS {
            return Err(());
        }
        let mut list = vec![0; count as usize];
        match read(&mut list) {
            CR_SUCCESS => return Ok(list),
            CR_BUFFER_SMALL => continue,
            _ => return Err(()),
        }
    }
    Err(())
}

fn collect_interfaces(
    found: &mut Snapshot,
    list: &[u16],
    mut resolve: impl FnMut(&[u16]) -> Result<Option<Device>, ()>,
) -> Result<(), ()> {
    for path in list.split_inclusive(|&v| v == 0).take_while(|s| s.len() > 1) {
        if path.last() != Some(&0) {
            return Err(());
        }
        // One interface may disappear mid-scan, or belong to a virtual
        // device with no readable parent. Keep the other devices. The
        // selected USB parent is checked independently of these paths.
        if let Ok(Some(device)) = resolve(path) {
            merge(found, device);
        }
    }
    Ok(())
}

pub fn enumerate() -> Result<Snapshot, ()> {
    let mut found = Snapshot::new();
    unsafe {
        let present = CM_GET_DEVICE_INTERFACE_LIST_PRESENT;
        for (class, keyboard) in [
            (GUID_DEVINTERFACE_KEYBOARD, true),
            (GUID_DEVINTERFACE_MOUSE, false),
        ] {
            let list = read_interfaces(
                |count| CM_Get_Device_Interface_List_SizeW(count, &class, PCWSTR::null(), present),
                |list| CM_Get_Device_Interface_ListW(&class, PCWSTR::null(), list, present),
            )?;
            collect_interfaces(&mut found, &list, |path| parent(PCWSTR(path.as_ptr()), keyboard))?;
        }
    }
    Ok(found)
}

pub enum Command {
    Refresh(Instant),
    Instance { at: Instant, generation: u64, removed: bool },
    Wake,
    Learn,
    Pin(Option<Device>),
    Resume(u64),
}
pub struct State {
    pub epoch: u64,
    pub tracker: Tracker,
    pub error: bool,
    pub polling: bool,
    pub quiet: bool,
    pub parent_watch: bool,
    pub fast: bool,
    pub event: Option<Instant>,
    pub matched: Instant,
}
impl Worker {
    pub fn set_low_power(&self, value: bool) {
        if self.low_power.swap(value, Ordering::Relaxed) && !value {
            // The worker may be in its long idle wait when a border becomes visible.
            let _ = self.tx.send(Command::Wake);
        }
    }
}
pub struct Worker {
    low_power: Arc<AtomicBool>,
    pub tx: Sender<Command>,
    pub rx: Receiver<State>,
}

struct Callback {
    tx: Sender<Command>,
    generation: Option<u64>,
}

unsafe extern "system" fn notify(
    _: HCMNOTIFICATION,
    ctx: *const std::ffi::c_void,
    action: CM_NOTIFY_ACTION,
    _: *const CM_NOTIFY_EVENT_DATA,
    _: u32,
) -> u32 {
    let callback = &*(ctx as *const Callback);
    let at = Instant::now();
    let cmd = match callback.generation {
        Some(generation) => Command::Instance {
            at, generation, removed: action == CM_NOTIFY_ACTION_DEVICEINSTANCEREMOVED,
        },
        None => Command::Refresh(at),
    };
    let _ = callback.tx.send(cmd);
    0
}

struct Subscription {
    handle: HCMNOTIFICATION,
    // CM may use this address until unregistration has completed.
    callback: *mut Callback,
}
impl Drop for Subscription {
    fn drop(&mut self) {
        unsafe {
            // A failed unregister may still allow notifications. Keep the
            // context valid in that exceptional case rather than freeing it.
            if CM_Unregister_Notification(self.handle) == CR_SUCCESS {
                drop(Box::from_raw(self.callback));
            }
        }
    }
}
fn watch(class: GUID, tx: &Sender<Command>) -> Option<Subscription> {
    let filter = CM_NOTIFY_FILTER {
        cbSize: std::mem::size_of::<CM_NOTIFY_FILTER>() as u32,
        FilterType: CM_NOTIFY_FILTER_TYPE_DEVICEINTERFACE,
        u: CM_NOTIFY_FILTER_0 {
            DeviceInterface: CM_NOTIFY_FILTER_0_0 { ClassGuid: class },
        },
        ..Default::default()
    };
    register(filter, tx, None)
}

fn watch_parent(target: &Option<Device>, tx: &Sender<Command>, generation: u64) -> Option<Subscription> {
    let device = target.as_ref().filter(|d| physical_usb(&d.id))?;
    let id = super::wide(&device.id);
    let mut data = CM_NOTIFY_FILTER_0_2::default();
    data.InstanceId.get_mut(..id.len())?.copy_from_slice(&id);
    register(CM_NOTIFY_FILTER {
        cbSize: std::mem::size_of::<CM_NOTIFY_FILTER>() as _,
        FilterType: CM_NOTIFY_FILTER_TYPE_DEVICEINSTANCE,
        u: CM_NOTIFY_FILTER_0 { DeviceInstance: data },
        ..Default::default()
    }, tx, Some(generation))
}

fn node_status(id: &str) -> Node {
    let id = super::wide(id);
    let mut node = 0;
    let mut flags = CM_DEVNODE_STATUS_FLAGS::default();
    let mut problem = CM_PROB::default();
    unsafe {
        match CM_Locate_DevNodeW(&mut node, PCWSTR(id.as_ptr()), CM_LOCATE_DEVNODE_NORMAL) {
            CR_SUCCESS => {}
            CR_NO_SUCH_DEVNODE => return Node::Absent,
            _ => return Node::Unknown,
        }
        match CM_Get_DevNode_Status(&mut flags, &mut problem, node, 0) {
            CR_SUCCESS if flags.0 & DN_STARTED.0 != 0 => Node::Started,
            CR_SUCCESS => Node::Stopped,
            CR_NO_SUCH_DEVNODE => Node::Absent,
            _ => Node::Unknown,
        }
    }
}

fn register(
    filter: CM_NOTIFY_FILTER, tx: &Sender<Command>, generation: Option<u64>,
) -> Option<Subscription> {
    let callback = Box::into_raw(Box::new(Callback { tx: tx.clone(), generation }));
    let mut handle = HCMNOTIFICATION::default();
    let result = unsafe {
        CM_Register_Notification(
            &filter,
            Some(callback.cast_const().cast()),
            Some(notify),
            &mut handle,
        )
    };
    if result == CR_SUCCESS {
        Some(Subscription { handle, callback })
    } else {
        // The callback was never registered.
        unsafe { drop(Box::from_raw(callback)) };
        None
    }
}

// Check only the selected node while an indicator is visible. Do not
// enumerate the HID tree on each short wake, or poll while gaming.
fn wait_for_change(
    commands: &Receiver<Command>, tracker: &Tracker, sleeping: &AtomicBool,
    generation: u64, wait: u64, started: bool,
) -> Option<Command> {
    let deadline = Instant::now() + Duration::from_millis(wait);
    loop {
        let remaining = deadline.saturating_duration_since(Instant::now());
        let probe = tracker.target.as_ref().filter(|d| {
            physical_usb(&d.id) && tracker.online() && !sleeping.load(Ordering::Relaxed)
        });
        let timeout = if probe.is_some() {
            remaining.min(Duration::from_millis(100))
        } else {
            remaining
        };
        match commands.recv_timeout(timeout) {
            Ok(command) => return Some(command),
            Err(mpsc::RecvTimeoutError::Disconnected) => return None,
            Err(mpsc::RecvTimeoutError::Timeout) => {}
        }
        if Instant::now() >= deadline {
            return None;
        }
        if let Some(d) = probe {
            if sleeping.load(Ordering::Relaxed) { continue; }
            let node = node_status(&d.id);
            if node == Node::Absent || (started && node == Node::Stopped) {
                return Some(Command::Instance { at: Instant::now(), generation, removed: true });
            }
        }
    }
}

pub fn spawn(hwnd: HWND, initial: Option<Device>) -> Worker {
    let (tx, commands) = mpsc::channel();
    let (send, rx) = mpsc::channel();
    let window = hwnd.0 as usize;
    let low_power = Arc::new(AtomicBool::new(false));
    let sleeping = low_power.clone();
    let callback = tx.clone();
    thread::spawn(move || {
        // Enumeration may involve many Plug and Play service calls. Keep
        // these off both the UI thread and the game's normal priority queue.
        unsafe {
            let _ = SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
        }
        // Register first. Drop registrations before releasing the stable callback context.
        let watches: Vec<_> = [
            GUID_DEVINTERFACE_KEYBOARD,
            GUID_DEVINTERFACE_MOUSE,
            GUID_DEVINTERFACE_USB_DEVICE,
        ]
        .into_iter()
        .filter_map(|guid| watch(guid, &callback))
        .collect();
        let polling = watches.len() != 3;
        let start = Instant::now();
        let clock = || start.elapsed().as_millis() as u64;
        let mut state = Tracker::default();
        state.select(initial);
        let mut epoch = 0;
        let mut generation = 0;
        let mut gate = ParentGate::default();
        let mut watch_id = watch_parent(&state.target, &callback, generation);
        let mut event = None;
        let mut instance_event = None;
        let mut settle = None;
        let mut quiet = true;
        let mut failures = 0u32;
        let publish = |msg| {
            if send.send(msg).is_err() {
                return false;
            }
            unsafe {
                let _ = PostMessageW(Some(HWND(window as _)), WM_SCAN, WPARAM(0), LPARAM(0));
            }
            true
        };
        let mut forced_removal = false;
        loop {
            // A physical parent can be online well before the HID stack is
            // ready. Notify the UI before going through every composite child.
            let selected = state.target.clone().filter(|d| physical_usb(&d.id));
            let signal = if forced_removal {
                forced_removal = false;
                Node::Absent
            } else {
                selected.as_ref().map_or(Node::Unknown, |d|
                    gate.observe(clock(), node_status(&d.id)))
            };
            if signal == Node::Absent {
                if let Some(d) = &selected {
                    if state.remove_parent(&d.id) {
                        if !publish(State {
                            epoch, tracker: state.clone(), error: false, polling, quiet,
                            parent_watch: watch_id.is_some(), fast: true,
                            event: instance_event.or(event), matched: Instant::now(),
                        }) {
                            break;
                        }
                        quiet = false;
                    }
                }
            }
            let parent = selected.as_ref().filter(|_| signal == Node::Started);
            if parent.is_some_and(|d| state.confirm_parent(&d.id)) {
                if !publish(State {
                    epoch, tracker: state.clone(), error: false, polling, quiet,
                    parent_watch: watch_id.is_some(), fast: true,
                    event: instance_event.or(event), matched: Instant::now(),
                }) {
                    break;
                }
                quiet = false;
            }
            let scan = enumerate();
            let now = clock();
            if let Ok(mut snapshot) = scan {
                if let Some(d) = parent {
                    merge(&mut snapshot, d.clone());
                } else if signal == Node::Absent {
                    if let Some(d) = &selected {
                        snapshot.remove(&d.id);
                    }
                }
                state.observe(now, snapshot);
                failures = 0;
            } else {
                failures += 1;
            }
            state.expire(now);
            if !publish(State {
                epoch, tracker: state.clone(), error: failures >= 3, polling, quiet,
                parent_watch: watch_id.is_some(), fast: false,
                event: instance_event.or(event), matched: Instant::now(),
            }) {
                break;
            }
            if failures == 0 {
                quiet = false;
            }
            // Notifications, debounce deadlines and retries still wake immediately.
            let mut wait = if polling {
                500
            } else if sleeping.load(Ordering::Relaxed) {
                15_000
            } else {
                1500
            };
            if failures > 0 {
                wait = if failures > 4 { 1000 } else { 120 };
            } else if let Some(deadline) = state.next_check() {
                wait = wait.min(deadline.saturating_sub(now));
            }
            if let Some(at) = settle {
                if now >= at {
                    settle = None;
                    event = None;
                    instance_event = None;
                } else {
                    wait = wait.min(at - now);
                    if !state.online() && state.target.is_some() {
                        wait = wait.min(55);
                    }
                }
            }
            if let Some(at) = state.learning_until {
                wait = wait.min(at.saturating_sub(now));
            }
            if let Some(first) = wait_for_change(&commands, &state, &sleeping, generation, wait, gate.started()) {
                for cmd in std::iter::once(first).chain(commands.try_iter()) {
                    match cmd {
                        Command::Learn => state.learn(clock()),
                        Command::Pin(device) => {
                            state.select(device);
                            generation = generation.wrapping_add(1);
                            gate = ParentGate::default();
                            forced_removal = false;
                            watch_id = watch_parent(&state.target, &callback, generation);
                            event = None;
                            instance_event = None;
                            quiet = true;
                        }
                        Command::Resume(next_epoch) => {
                            state.resume();
                            epoch = next_epoch;
                            generation = generation.wrapping_add(1);
                            watch_id = watch_parent(&state.target, &callback, generation);
                            event = None;
                            instance_event = None;
                            failures = 0;
                            gate = ParentGate::default();
                            forced_removal = false;
                            quiet = true;
                            settle = Some(clock() + 250);
                        }
                        Command::Wake => {}
                        Command::Refresh(at) => {
                            event.get_or_insert(at);
                            settle = Some(clock() + 350);
                        }
                        Command::Instance { at, generation: epoch, removed } => {
                            if epoch != generation { continue; }
                            instance_event = Some(at);
                            if removed {
                                gate.removed(clock());
                                forced_removal = true;
                            } else {
                                gate.arrived();
                                forced_removal = false;
                            }
                            settle = Some(clock() + 600);
                        }
                    }
                }
            }
        }
        drop(watch_id);
        drop(watches);
        drop(callback);
    });
    Worker { tx, rx, low_power }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn interface_list_growth_retries_with_new_size_and_is_bounded() {
        let mut sizes = [2, 5].into_iter();
        let list = read_interfaces(
            |n| { *n = sizes.next().unwrap(); CR_SUCCESS },
            |buf| if buf.len() < 5 { CR_BUFFER_SMALL } else { CR_SUCCESS },
        ).unwrap();
        assert_eq!(list.len(), 5);
        let mut calls = 0;
        assert!(read_interfaces(
            |n| { *n = 3; CR_SUCCESS },
            |_| { calls += 1; CR_BUFFER_SMALL },
        ).is_err());
        assert_eq!(calls, 3);
    }

    #[test]
    fn stale_interface_does_not_hide_other_keyboards() {
        let mut found = Snapshot::new();
        let paths: Vec<u16> = "a\0gone\0b\0\0".encode_utf16().collect();
        collect_interfaces(&mut found, &paths, |path| {
            assert_eq!(path.last(), Some(&0));
            let id = decode(path);
            if id == "gone" {
                return Err(());
            }
            Ok(Some(Device { id, name: "Keyboard".into(), keyboard: true }))
        }).unwrap();
        assert_eq!(found.len(), 2);
        assert!(found.contains_key("a") && found.contains_key("b"));
        assert!(collect_interfaces(&mut found, &[65, 66], |_| panic!("unterminated")).is_err());
    }
}
