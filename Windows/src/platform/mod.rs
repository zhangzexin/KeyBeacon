mod card;
mod diagnostic;
mod gpu;
mod glass;
mod scene;
mod shader;
mod startup;
mod tray;
mod usb;
mod window;
use crate::{detection::*, visual::*};
use scene::Scene;
use card::panel::{Hit, Panel};
use serde::{Deserialize, Serialize};
use std::{cell::RefCell, fs, path::PathBuf};
use windows::{
    core::{w, Result, PCWSTR},
    Win32::{
        Foundation::*,
        System::{Com::*, LibraryLoader::GetModuleHandleW},
        UI::{HiDpi::*, WindowsAndMessaging::*},
    },
};

#[derive(Serialize, Deserialize, PartialEq, Eq, Clone, Copy, Default)]
enum GameMode {
    #[default]
    Auto,
    Tray,
    Always,
}

#[derive(Serialize, Deserialize)]
#[serde(default)]
pub struct Config {
    target: Option<Device>,
    style: Style,
    theme: usize,
    motion: Motion,
    width: f32,
    glow: f32,
    scope: Scope,
    monitor: String,
    software: bool,
    acrylic: bool,
    game: GameMode,
    layers: [bool; 4],
    sound: bool,
}
impl Default for Config {
    fn default() -> Self {
        Self {
            target: None,
            style: Style::Pill,
            theme: 0,
            motion: Motion::Breathe,
            width: 3.,
            glow: 0.75,
            scope: Scope::Primary,
            monitor: String::new(),
            software: false,
            acrylic: true,
            game: GameMode::Auto,
            layers: [true; 4],
            sound: false,
        }
    }
}
impl Config {
    fn layer(&self, i: usize) -> bool {
        if self.style == Style::All {
            self.layers[i]
        } else {
            i == 3 || [Style::Pill, Style::Border, Style::Hud][i] == self.style
        }
    }
}
fn folder() -> PathBuf {
    PathBuf::from(std::env::var_os("LOCALAPPDATA").unwrap_or_default()).join("KeyBeacon")
}
fn instance() -> HINSTANCE {
    unsafe { GetModuleHandleW(None).unwrap().into() }
}
// LoadIconW returns a shared handle. Never pass it to DestroyIcon.
fn app_icon() -> Result<HICON> {
    unsafe { LoadIconW(Some(instance()), PCWSTR(1usize as *const u16)) }
}

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain([0]).collect()
}
pub fn alert(text: &str) {
    unsafe {
        MessageBoxW(
            None,
            PCWSTR(wide(text).as_ptr()),
            w!("KeyBeacon"),
            MB_OK | MB_ICONWARNING,
        );
    }
}
const WM_SCAN: u32 = WM_APP + 1;
const WM_TRAY: u32 = WM_APP + 2;
const WM_PREVIEW: u32 = WM_APP + 3;
const WM_ACTION: u32 = WM_APP + 4;
const WM_REPAIR: u32 = WM_APP + 5;
const WM_PANEL: u32 = WM_APP + 6;
const WM_MENU: u32 = WM_APP + 7;
struct App {
    hwnd: HWND,
    config: Config,
    scene: Scene,
    panel: Option<Panel>,
    panel_dirty: bool,
    worker: usb::Worker,
    state: usb::State,
    timer: u32,
    taskbar: u32,
    tip: String,
    actions: Vec<tray::Action>,
    save_error: bool,
    trial: bool,
    transitions: [u32; 2],
    repair_queued: std::cell::Cell<bool>,
    latency: Option<(Option<std::time::Instant>, std::time::Instant, bool)>,
}
impl App {
    fn device_name(&self) -> String {
        self.config
            .target
            .as_ref()
            .map(|d| d.name.clone())
            .unwrap_or_else(|| "USB Keyboard".to_owned())
    }
    unsafe fn dismiss(&mut self) {
        let _ = KillTimer(Some(self.hwnd),2);
        self.panel = None;
    }
    unsafe fn toggle(&mut self) {
        if self.panel.is_some() {
            self.dismiss();
            return;
        }
        let mut anchor = POINT::default();
        let _ = GetCursorPos(&mut anchor);
        match Panel::open(self, anchor, self.config.style == Style::All) {
            Ok(p) => self.panel = Some(p),
            Err(_) => { let _ = PostMessageW(Some(self.hwnd),WM_MENU,WPARAM(0),LPARAM(0)); }
        }
    }
    unsafe fn panel_event(&mut self, kind: usize, pos: isize) {
        let Some(mut panel) = self.panel.take() else { return };
        if kind == 0 && pos == panel.handle().0 as isize {
            let _ = KillTimer(Some(self.hwnd),2);
            return;
        }
        let hit = panel.interaction(kind,pos,self);
        match hit {
            Some(Hit::Menu) => {
                let _ = KillTimer(Some(self.hwnd),2);
                let _ = PostMessageW(Some(self.hwnd),WM_MENU,WPARAM(0),LPARAM(0));
                return;
            }
            Some(Hit::Act(a)) => self.perform(a),
            Some(Hit::Expand) => {
                panel.expanded = !panel.expanded;
                if panel.expanded && self.config.style != Style::All {
                    self.perform(tray::Action::Style(Style::All));
                }
            }
            Some(Hit::Display) => {
                if let Some(first) = self.scene.monitors.first() {
                    self.perform(tray::Action::Screen(Scope::Fixed,first.id.clone()));
                }
            }
            None => {
                self.panel = Some(panel);
                return;
            }
        }
        panel.expanded &= self.config.style == Style::All;
        self.panel = Some(panel);
        self.panel_dirty = true;
        self.update();
    }
    fn preview(&mut self) {
        if self.config.game == GameMode::Tray { return; }
        self.scene.show(self.device_name(), true, true);
    }
    fn save(&mut self) {
        self.save_error = fs::create_dir_all(folder())
            .and_then(|_| {
                let tmp = folder().join("prototype.tmp");
                fs::write(&tmp, serde_json::to_vec_pretty(&self.config)?)?;
                fs::rename(tmp, folder().join("prototype.json"))
            })
            .is_err();
    }
    unsafe fn refresh(&mut self) {
        while let Ok(next) = self.worker.rx.try_recv() {
            // A scan already in the queue when the system woke up describes
            // the previous USB tree. Only the worker can confirm the new one.
            if next.epoch != self.state.epoch {
                continue;
            }
            self.panel_dirty |= self.panel.is_some() && (
                self.state.tracker.candidates != next.tracker.candidates ||
                self.state.tracker.stable != next.tracker.stable || self.state.error != next.error
                || self.state.tracker.learning_until != next.tracker.learning_until
                || self.state.tracker.target != next.tracker.target);
            let before = self.state.tracker.online() && !self.state.error;
            let after = next.tracker.online() && !next.error;
            let init = self.state.tracker.stable.is_none() || next.quiet || self.state.error;
            let target_changed = next.tracker.target != self.state.tracker.target;
            if target_changed {
                self.config.target = next.tracker.target.clone();
                self.save();
            }
            if before != after || target_changed {
                if after {
                    self.scene.show(self.device_name(), !init, false);
                    if !init && self.config.sound && self.config.game != GameMode::Tray
                        && (self.config.game == GameMode::Always
                            || window::fullscreen(&self.scene.monitors) == Some(false))
                    {
                        let _ = windows::Win32::System::Diagnostics::Debug::MessageBeep(MB_OK);
                    }
                } else {
                    // A real detach must not wait for another animation tick.
                    self.scene.disconnect();
                    if self.trial && before && !next.error {
                        let to_match = next.event.map(|t|
                            next.matched.saturating_duration_since(t).as_millis().to_string()
                        ).unwrap_or_else(|| "unknown".into());
                        let _ = fs::write(folder().join("departure.txt"), format!(
                            "detached={} parent_fast={} signal_to_match_ms={} match_to_clear_ms={} layers={}",
                            self.transitions[0]+1, next.fast, to_match,
                            next.matched.elapsed().as_millis(), self.scene.surfaces().0
                        ));
                    }
                }
            }
            if self.trial
                && (init || target_changed || before != after || next.error != self.state.error)
            {
                if !init && !target_changed && !next.error && before != after {
                    self.transitions[usize::from(after)] += 1;
                    self.latency = after.then_some((next.event, next.matched, next.fast));
                }
                let _ = fs::create_dir_all(folder());
                let _ = fs::write(
                    folder().join("trial.txt"),
                    format!(
                        "online={} attached={} detached={} scan_error={} notifications={} parent_watch={}",
                        after, self.transitions[1], self.transitions[0], next.error, !next.polling, next.parent_watch
                    ),
                );
            }
            self.state = next;
        }
    }
    unsafe fn update(&mut self) {
        if self.scene.is_preview() && self.scene.age() >= 3.2 {
            if self.state.tracker.online() && !self.state.error {
                self.scene.show(self.device_name(), false, false);
            } else {
                self.scene.hide();
            }
        }
        self.scene.tick(&self.config);
        if let Some((start, matched, fast)) = self.latency.take() {
            let detect = start.map(|at| matched.saturating_duration_since(at).as_millis().to_string())
                .unwrap_or_else(|| "unknown".into());
            let _ = fs::write(folder().join("latency.txt"), format!(
                "attached={} parent_fast={} notification_to_match_ms={} match_to_ui_ms={} layers={} paused={}",
                self.transitions[1], fast, detect, matched.elapsed().as_millis(),
                self.scene.surfaces().0, self.scene.paused() || self.config.game == GameMode::Tray
            ));
        }
        self.worker.set_low_power(
            !self.scene.active() || self.scene.paused() || self.config.game == GameMode::Tray,
        );
        let interval = if self.scene.active() {
            self.scene.interval(&self.config)
        } else {
            0
        };
        if interval != self.timer {
            if self.timer != 0 {
                let _ = KillTimer(Some(self.hwnd), 1);
            }
            if interval != 0 {
                SetTimer(Some(self.hwnd), 1, interval, None);
            }
            self.timer = interval;
        }
        self.sync_icon();
        if self.panel_dirty || self.panel.as_ref().is_some_and(|p| p.preview != self.scene.is_preview()) {
            self.panel_dirty = false;
            if let Some(mut p) = self.panel.take() {
                if p.refresh(self).is_ok() {
                    self.panel = Some(p);
                }
            }
        }
    }
}
thread_local! {
    static APP: RefCell<Option<App>> = const { RefCell::new(None) };
    static PENDING_SCAN: std::cell::Cell<bool> = const { std::cell::Cell::new(false) };
}
unsafe extern "system" fn overlay(h: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
    match msg {
        WM_MOUSEACTIVATE => LRESULT(MA_NOACTIVATE as isize),
        WM_NCHITTEST => LRESULT(HTTRANSPARENT as isize),
        WM_ERASEBKGND => LRESULT(1),
        _ => DefWindowProcW(h, msg, wp, lp),
    }
}
unsafe extern "system" fn controller(h: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
    if msg == WM_CLOSE {
        PostQuitMessage(0);
        return LRESULT(0);
    }
    if msg == WM_MENU || (msg == WM_TRAY && matches!(lp.0 as u32, WM_RBUTTONUP | WM_CONTEXTMENU)) {
        APP.with(|cell| {
            if let Ok(mut slot) = cell.try_borrow_mut() {
                if let Some(a) = slot.as_mut() { a.dismiss(); }
            }
        });
        tray::popup(h);
        return LRESULT(0);
    }
    let handled = APP.with(|cell| {
        let Ok(mut guard) = cell.try_borrow_mut() else {
            if msg == WM_SCAN {
                // Shell/COM calls can pump the queue inside an existing update.
                // Defer once, without spinning the nested dispatch loop.
                PENDING_SCAN.set(true);
                return true;
            }
            return false;
        };
        let Some(app) = guard.as_mut() else {
            return false;
        };
        match msg {
            WM_TRAY if lp.0 as u32 == WM_LBUTTONUP => {
                app.toggle();
                return true;
            }
            WM_PANEL => {
                app.panel_event(wp.0,lp.0);
                return true;
            }
            WM_TIMER if wp.0 == 2 => {
                if let Some(panel) = &app.panel { panel.fade(h); }
                else { let _ = KillTimer(Some(h),2); }
                return true;
            }
            WM_REPAIR => {
                app.repair_queued.set(false);
                app.scene.repair();
                return true;
            }
            WM_SCAN => app.refresh(),
            WM_TIMER if wp.0 == 1 => {}
            WM_ACTION => app.act(wp.0),
            WM_PREVIEW => app.preview(),
            WM_DISPLAYCHANGE | WM_SETTINGCHANGE | WM_DPICHANGED => {
                // Explorer broadcasts settings changes when opening flyouts.
                // A work area change does not invalidate the four edge surfaces.
                let monitors = window::screens();
                if app.scene.monitors == monitors {
                    return true;
                }
                let same_edges = monitors.len() == app.scene.monitors.len()
                    && monitors.iter().zip(&app.scene.monitors).all(|(a,b)|
                        a.full == b.full && a.dpi == b.dpi && a.id == b.id);
                if !same_edges || app.config.style != Style::Border {
                    app.scene.reset();
                }
                app.dismiss();
                app.scene.monitors = monitors;
            }
            WM_POWERBROADCAST if matches!(wp.0, 7 | 18) => {
                app.dismiss();
                app.state.epoch = app.state.epoch.wrapping_add(1);
                app.state.tracker.resume();
                app.scene.disconnect();
                let _ = app.worker.tx.send(usb::Command::Resume(app.state.epoch));
                app.scene.monitors = window::screens();
            }
            other if other == app.taskbar => {
                app.tip.clear();
                app.scene.explorer_changed();
            }
            _ => return false,
        }
        app.update();
        true
    });
    if PENDING_SCAN.get() && APP.with(|cell| cell.try_borrow_mut().is_ok()) {
        PENDING_SCAN.set(false);
        let _ = PostMessageW(Some(h), WM_SCAN, WPARAM(0), LPARAM(0));
    }
    if handled {
        LRESULT(0)
    } else {
        DefWindowProcW(h, msg, wp, lp)
    }
}
pub fn check() -> Result<()> {
    // The distributed x64 MSVC binary must include a decodable icon.
    #[cfg(all(target_arch = "x86_64", target_env = "msvc"))]
    app_icon()?;
    diagnostic::check()
}

pub fn run() -> Result<()> {
    unsafe {
        let _ = SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok()?;
        let ctl = w!("KeyBeaconPrototypeControl");
        let check = std::env::args().any(|a| a == "--diagnose");
        let startup = std::env::args_os().any(|a| a == "--startup");
        if !check {
            if let Ok(h) = FindWindowW(ctl, None) {
                if !startup {
                    let _ = PostMessageW(Some(h), WM_PREVIEW, WPARAM(0), LPARAM(0));
                }
                CoUninitialize();
                return Ok(());
            }
        }
        let icon = app_icon().unwrap_or_default();
        for (name, proc) in [
            (
                ctl,
                Some(controller as unsafe extern "system" fn(_, _, _, _) -> _),
            ),
            (w!("KeyBeaconOverlay"), Some(overlay)),
            (w!("KeyBeaconPanel"), Some(card::panel::proc)),
        ] {
            let class = WNDCLASSW {
                hInstance: instance(),
                hIcon: icon,
                lpfnWndProc: proc,
                lpszClassName: name,
                ..Default::default()
            };
            if RegisterClassW(&class) == 0 {
                return Err(windows::core::Error::from_win32());
            }
        }
        if check {
            let result = diagnostic::run();
            glass::shutdown();
            CoUninitialize();
            return result;
        }
        let h = CreateWindowExW(
            WS_EX_TOOLWINDOW,
            ctl,
            w!("KeyBeacon"),
            WS_POPUP,
            0,
            0,
            0,
            0,
            None,
            None,
            Some(instance()),
            None,
        )?;
        let settings = folder().join("prototype.json");
        let first_launch = !settings.exists() && std::env::args_os().len() == 1;
        let mut config: Config = fs::read(settings)
            .ok()
            .and_then(|v| serde_json::from_slice(&v).ok())
            .unwrap_or_default();
        config.theme = config.theme.min(5);
        config.glow = config.glow.clamp(0., 1.);
        config.width = config.width.clamp(1.5, 8.);
        let mut tracker = Tracker::default();
        tracker.select(config.target.clone());
        let worker = usb::spawn(h, config.target.clone());
        let mut app = App {
            hwnd: h,
            scene: Scene::new(),
            panel: None,
            panel_dirty: false,
            config,
            worker,
            timer: 0,
            taskbar: RegisterWindowMessageW(w!("TaskbarCreated")),
            tip: String::new(),
            actions: vec![],
            state: usb::State {
                epoch: 0,
                tracker,
                error: false,
                polling: false,
                quiet: true,
                fast: false,
                event: None,
                matched: std::time::Instant::now(),
                parent_watch: false,
            },
            save_error: false,
            trial: std::env::args().any(|a| a == "--trial"),
            transitions: [0, 0],
            repair_queued: std::cell::Cell::new(false),
            latency: None,
        };
        if std::env::args().any(|a| a == "--preview") {
            app.preview();
        }
        app.update();
        if first_launch && window::fullscreen(&app.scene.monitors) == Some(false) {
            // Explorer may put the new tray icon in its overflow menu.
            app.toggle();
        }
        APP.with(|cell| cell.replace(Some(app)));
        let mut msg = MSG::default();
        while GetMessageW(&mut msg, None, 0, 0).0 > 0 {
            let _ = TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        APP.with(|cell| {
            if let Some(app) = cell.take() {
                app.remove_icon();
            }
        });
        let _ = DestroyWindow(h);
        glass::shutdown();
        CoUninitialize();
    }
    Ok(())
}
