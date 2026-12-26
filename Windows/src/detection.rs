//! Reconcile device *presence*, never key events. Time is monotonic milliseconds.
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Device {
    // The physical USB parent instance includes a serial or a port-specific suffix.
    pub id: String,
    pub name: String,
    pub keyboard: bool,
}

pub type Snapshot = BTreeMap<String, Device>;

pub fn physical_usb(id: &str) -> bool {
    let mut parts = id.split('\\');
    let bus = parts.next();
    let model = parts.next().unwrap_or("");
    bus == Some("USB")
        && model.starts_with("VID_")
        && model.contains("&PID_")
        && !model.contains("&MI_")
        && parts.next().is_some_and(|s| !s.is_empty())
}

pub fn merge(devices: &mut Snapshot, device: Device) {
    // Some remote desktop drivers expose a virtual keyboard under a USB root.
    if device
        .name
        .trim()
        .eq_ignore_ascii_case("Virtual Input Device")
    {
        return;
    }
    devices
        .entry(device.id.clone())
        .and_modify(|known| {
            known.keyboard |= device.keyboard;
        })
        .or_insert(device);
}

// A stopped USB node may remain locatable until its child interfaces
// finish removal. Keep stale scans from undoing a confirmed disconnect.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Node {
    Started,
    Stopped,
    Absent,
    Unknown,
}
#[derive(Default)]
pub struct ParentGate {
    removed: Option<u64>,
    started: bool,
}
impl ParentGate {
    pub fn started(&self) -> bool {
        self.started
    }
    pub fn removed(&mut self, now: u64) {
        self.removed = Some(now);
        self.started = false;
    }
    pub fn arrived(&mut self) {
        self.removed = None;
    }
    pub fn observe(&mut self, now: u64, node: Node) -> Node {
        if node == Node::Absent || (node == Node::Stopped && self.started) {
            if self.removed.is_none() {
                self.removed(now);
            }
            return Node::Absent;
        }
        if let Some(at) = self.removed {
            // A fresh instance-arrival clears this immediately. Without an
            // event allow recovery by a later, confirmed running node.
            if node != Node::Started || now.saturating_sub(at) < 500 {
                return Node::Absent;
            }
            self.arrived();
        }
        if node == Node::Started {
            self.started = true;
        }
        node
    }
}

#[derive(Default, Clone)]
pub struct Tracker {
    // None means waiting for a successful first enumeration, not an empty desktop.
    pub stable: Option<Snapshot>,
    pending: BTreeMap<String, u64>,
    departed: BTreeSet<String>,
    pub target: Option<Device>,
    pub learning_until: Option<u64>,
    pub candidates: Snapshot,
}

impl Tracker {
    pub fn resume(&mut self) {
        let target = self.target.take();
        *self = Self { target, ..Self::default() };
    }

    // The small panel has two slots. Prefer devices which really made a
    // round trip over unrelated, always-present mice and keyboard receivers.
    pub fn panel_devices(&self) -> Vec<Device> {
        let mut out = Vec::with_capacity(2);
        let connected = self.stable.iter().flat_map(|s| s.values());
        for device in self.target.iter()
            .chain(self.candidates.values())
            .chain(connected.clone().filter(|d| d.keyboard))
            .chain(connected.filter(|d| !d.keyboard))
        {
            if !out.iter().any(|d: &Device| d.id == device.id) {
                out.push(device.clone());
                if out.len() == 2 {
                    break;
                }
            }
        }
        out
    }

    pub fn online(&self) -> bool {
        self.target.as_ref().is_some_and(|d| {
            self.stable
                .as_ref()
                .is_some_and(|s| s.get(&d.id).is_some_and(|now| !d.keyboard || now.keyboard))
        })
    }

    // Only the explicitly selected physical USB parent may light the UI
    // before keyboard/mouse child interfaces are published by Windows.
    pub fn confirm_parent(&mut self, present_id: &str) -> bool {
        if self.online() || !physical_usb(present_id) {
            return false;
        }
        let (Some(d), Some(stable)) = (&self.target, &mut self.stable) else {
            return false;
        };
        if d.id != present_id {
            return false;
        }
        self.pending.remove(present_id);
        stable.insert(d.id.clone(), d.clone());
        if self.departed.remove(present_id) && self.learning_until.is_some() {
            self.candidates.insert(d.id.clone(), d.clone());
        }
        true
    }

    pub fn remove_parent(&mut self, id: &str) -> bool {
        if !self.target.as_ref().is_some_and(|d| d.id == id) {
            return false;
        }
        self.pending.remove(id);
        if let Some(d) = self.stable.as_mut().and_then(|s| s.remove(id)) {
            if d.keyboard {
                self.departed.insert(d.id);
            }
            return true;
        }
        false
    }

    pub fn select(&mut self, device: Option<Device>) {
        self.target = device;
        self.learning_until = None;
        self.departed.clear();
        self.candidates.clear();
    }

    pub fn learn(&mut self, now: u64) {
        self.learning_until = Some(now + 15000);
        self.departed.clear();
        self.candidates.clear();
    }

    pub fn expire(&mut self, now: u64) {
        if self.learning_until.is_some_and(|end| now >= end) {
            self.learning_until = None;
            self.departed.clear();
        }
    }

    // Advancing requires a fresh, successful scan. Unrelated interface changes
    // cannot extend another device's pending deadline.
    pub fn next_check(&self) -> Option<u64> {
        self.pending.values().min().copied()
    }

    pub fn observe(&mut self, now: u64, current: Snapshot) {
        self.expire(now);
        let Some(old) = &mut self.stable else {
            self.pending.clear();
            self.departed.clear();
            self.candidates.clear();
            self.stable = Some(current);
            return;
        };
        let ids: BTreeSet<String> = old.keys().chain(current.keys()).cloned().collect();
        self.pending.retain(|id, _| ids.contains(id));
        for id in ids {
            let found = current.get(&id);
            let before = old.get(&id);
            if before.map(|d| d.keyboard) == found.map(|d| d.keyboard) {
                self.pending.remove(&id);
                if let Some(d) = found {
                    old.insert(id, d.clone());
                }
                continue;
            }
            let entering = found.is_some_and(|d| d.keyboard || before.is_none());
            let deadline = self
                .pending
                .entry(id.clone())
                .or_insert(now + if entering { 60 } else { 220 });
            if now < *deadline {
                continue;
            }
            self.pending.remove(&id);
            if before.is_some_and(|d| d.keyboard) && !found.is_some_and(|d| d.keyboard) {
                self.departed.insert(id.clone());
            }
            match found {
                None => {
                    old.remove(&id);
                }
                Some(device) => {
                    old.insert(id.clone(), device.clone());
                    if device.keyboard
                        && self.departed.remove(&id)
                        && (self.target.is_none() || self.learning_until.is_some())
                    {
                        self.candidates.insert(id, device.clone());
                    }
                }
            }
        }
        self.candidates
            .retain(|id, _| old.get(id).is_some_and(|d| d.keyboard));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn devices(keys: &[&str]) -> Snapshot {
        keys.iter()
            .map(|id| {
                (
                    id.to_string(),
                    Device {
                        id: id.to_string(),
                        name: "receiver".into(),
                        keyboard: true,
                    },
                )
            })
            .collect()
    }
    #[test]
    fn disconnect_preempts_debounce_and_stale_snapshot() {
        let id = r"USB\VID_1234&PID_5678\abc";
        let pair = devices(&[id]);
        let mut t = Tracker::default();
        t.select(Some(pair[id].clone()));
        t.observe(0, pair);
        t.observe(1, Snapshot::new());
        assert!(t.online());
        assert!(!t.remove_parent(r"USB\VID_1234&PID_5678\other"));
        assert!(t.remove_parent(id));
        assert!(!t.online() && t.next_check().is_none());
        assert!(!t.remove_parent(id));
        let mut gate = ParentGate::default();
        assert_eq!(gate.observe(0, Node::Started), Node::Started);
        assert_eq!(gate.observe(2, Node::Stopped), Node::Absent);
        assert_eq!(gate.observe(3, Node::Started), Node::Absent);
        assert_eq!(gate.observe(50, Node::Unknown), Node::Absent);
        gate.arrived();
        assert_eq!(gate.observe(60, Node::Started), Node::Started);
        assert!(t.confirm_parent(id));
        assert!(t.online());
    }

    #[test]
    fn parent_poll_recovers_without_notification() {
        let mut gate = ParentGate::default();
        assert_eq!(gate.observe(0, Node::Stopped), Node::Stopped);
        assert_eq!(gate.observe(10, Node::Started), Node::Started);
        assert_eq!(gate.observe(20, Node::Unknown), Node::Unknown);
        gate.removed(25);
        assert_eq!(gate.observe(200, Node::Started), Node::Absent);
        assert_eq!(gate.observe(525, Node::Started), Node::Started);
    }

    #[test]
    fn exact_parent_arrival_precedes_hid_and_is_not_replayed() {
        let id = r"USB\VID_1234&PID_5678\abc";
        let mut t = Tracker::default();
        let pair = devices(&[id]);
        t.select(Some(pair[id].clone()));
        t.observe(0, Snapshot::new());
        assert!(!t.confirm_parent(r"USB\VID_1234&PID_5678\xyz"));
        assert!(t.confirm_parent(id));
        assert!(t.online());
        assert!(!t.confirm_parent(id));
        t.observe(80, pair);
        t.observe(100, Snapshot::new());
        assert!(t.online());
        t.observe(320, Snapshot::new());
        assert!(!t.online());
        t.select(None);
        assert!(!t.confirm_parent(id));
    }
    #[test]
    fn virtual_receiver_is_not_a_kvm_candidate() {
        let mut snapshot = Snapshot::new();
        merge(
            &mut snapshot,
            Device {
                id: "usb".into(),
                name: "Virtual Input Device".into(),
                keyboard: true,
            },
        );
        assert!(snapshot.is_empty());
    }
    #[test]
    fn excludes_internal_and_composite_nodes() {
        for id in [
            r"ACPI\PNP0303\1",
            r"HID\VID_046D&PID_FFFF\2",
            r"USB\VID_1234&PID_ABCD&MI_02\3",
            r"USB\ROOT_HUB30\4",
        ] {
            assert!(!physical_usb(id));
        }
        assert!(physical_usb(r"USB\VID_1234&PID_ABCD\3&2&1"));
    }
    #[test]
    fn merge_collections_without_making_mouse_a_keyboard() {
        let mut s = devices(&["usb"]);
        let mut mouse = s["usb"].clone();
        mouse.keyboard = false;
        merge(&mut s, mouse.clone());
        assert_eq!(s.len(), 1);
        let mut tracker = Tracker::default();
        tracker.select(Some(s["usb"].clone()));
        tracker.observe(0, s);
        assert!(tracker.online());
        let mut mouse_only = Snapshot::new();
        merge(&mut mouse_only, mouse);
        tracker.observe(20, mouse_only.clone());
        tracker.observe(240, mouse_only);
        assert!(!tracker.online());
    }
    #[test]
    fn same_model_cold_start_and_descriptor_churn() {
        let mut t = Tracker::default();
        let pair = devices(&["switch", "fixed"]);
        let saved = serde_json::to_vec(&pair["switch"]).unwrap();
        t.select(serde_json::from_slice(&saved).unwrap());
        t.observe(0, devices(&["fixed"]));
        assert!(!t.online());
        t.observe(10, pair.clone());
        assert_eq!(t.next_check(), Some(70));
        t.observe(60, devices(&["fixed", "switch", "new"]));
        t.observe(70, pair.clone());
        assert!(t.online());
        t.observe(90, devices(&["fixed"]));
        t.observe(200, pair);
        assert!(t.online());
        assert_eq!(t.next_check(), None);
    }
    #[test]
    fn learning_requires_round_trip_and_explicit_confirmation() {
        let mut t = Tracker::default();
        t.observe(0, devices(&["switch", "fixed"]));
        t.learn(0);
        for n in [1, 221] {
            t.observe(n, devices(&["fixed", "other"]));
        }
        for n in [301, 361] {
            t.observe(n, devices(&["switch", "fixed", "other"]));
        }
        assert_eq!(t.candidates, devices(&["switch"]));
        assert!(!t.online());
        t.select(Some(t.candidates["switch"].clone()));
        assert!(t.online());
        t.learn(500);
        t.expire(15500);
        assert_eq!(t.learning_until, None);
    }
    #[test]
    fn panel_prioritizes_switched_keyboard_and_keeps_pin() {
        let mut t = Tracker::default();
        let mut all = devices(&["mouse", "fixed", "pinned", "switch"]);
        all.get_mut("mouse").unwrap().keyboard = false;
        t.select(Some(all["pinned"].clone()));
        t.observe(0, all.clone());
        t.learn(1);
        let mut away = all.clone();
        away.remove("switch");
        t.observe(2, away.clone());
        t.observe(222, away);
        t.observe(240, all.clone());
        t.observe(300, all.clone());
        assert_eq!(t.panel_devices(), vec![all["pinned"].clone(), all["switch"].clone()]);
        t.select(None);
        assert!(t.panel_devices().iter().all(|d| d.keyboard));
    }

    #[test]
    fn resume_discards_old_presence_but_keeps_selection() {
        let mut t = Tracker::default();
        let all = devices(&["switch"]);
        t.select(Some(all["switch"].clone()));
        t.observe(0, all.clone());
        t.learn(100);
        t.observe(120, Snapshot::new());
        assert!(t.online() && t.next_check().is_some());
        t.resume();
        assert!(!t.online() && t.stable.is_none() && t.next_check().is_none());
        assert_eq!(t.learning_until, None);
        t.observe(5000, Snapshot::new());
        assert!(!t.online());
        t.resume();
        t.observe(6000, all);
        assert!(t.online());
    }

    #[test]
    fn fifty_cycles_with_an_unrelated_receiver() {
        let mut t = Tracker::default();
        let both = devices(&["switch", "fixed"]);
        t.select(Some(both["switch"].clone()));
        t.observe(0, both.clone());
        let mut changes = 0;
        for i in 0..50 {
            for (offset, connected) in [
                (0, false),
                (219, false),
                (220, false),
                (300, true),
                (350, true),
                (360, true),
                (550, true),
            ] {
                let before = t.online();
                t.observe(
                    1 + i * 600 + offset,
                    if connected {
                        both.clone()
                    } else {
                        devices(&["fixed"])
                    },
                );
                changes += usize::from(before != t.online());
            }
            assert!(t.online());
        }
        assert_eq!(changes, 100);
    }
}
