use super::{card::Card, gpu::Gpu, window::*, Config, GameMode};
use crate::visual::{Edge, Motion, Scope, Style};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use windows::{
    core::Result,
    Win32::{Foundation::POINT, UI::WindowsAndMessaging::GetCursorPos},
};

fn timeline() -> f64 {
    // SwiftUI uses seconds since 2001-01-01 UTC for rotation and breathing.
    SystemTime::now().duration_since(UNIX_EPOCH)
        .unwrap_or_default().as_secs_f64() - 978_307_200.
}

struct Layer {
    index: usize,
    border: Option<Border>,
    pill: Option<Card>,
    hud: Option<Card>,
}
pub struct Scene {
    pub monitors: Vec<Screen>,
    layers: Vec<Layer>,
    gpu: Option<Gpu>,
    shell: Option<ShellWatch>,
    starter: Option<Border>,
    pub fallback: bool,
    pub problem: Option<String>,
    next_check: Instant,
    paused: bool,
    entered: Option<Instant>,
    leaving: Option<Instant>,
    transient: bool,
    preview: bool,
    name: String,
    machine: String,
    next_follow: Instant,
    last_cursor: usize,
}
impl Scene {
    pub unsafe fn new() -> Self {
        Self {
            monitors: screens(),
            layers: vec![],
            gpu: None,
            shell: None,
            starter: None,
            fallback: false,
            problem: None,
            next_check: Instant::now(),
            paused: false,
            entered: None,
            leaving: None,
            transient: false,
            preview: false,
            name: String::new(),
            machine: std::env::var("COMPUTERNAME")
                .unwrap_or("Windows".into())
                .chars()
                .take(24)
                .collect(),
            next_follow: Instant::now(),
            last_cursor: 0,
        }
    }
    pub unsafe fn disconnect(&mut self) {
        if let Some(first) = &self.starter {
            first.conceal();
        }
        for layer in &self.layers {
            if let Some(edge) = &layer.border {
                edge.conceal();
            }
        }
        self.stop();
    }
    pub fn stop(&mut self) {
        self.reset();
        self.entered = None;
        self.leaving = None;
        self.paused = false;
    }
    pub fn paused(&self) -> bool {
        self.paused
    }
    pub fn surfaces(&self) -> (usize, bool) {
        (self.layers.len() + usize::from(self.starter.is_some()), self.gpu.is_some())
    }
    pub fn reset(&mut self) {
        self.next_check = Instant::now();
        self.layers.clear();
        self.gpu = None;
        self.shell = None;
        self.starter = None;
        self.problem = None;
        self.fallback = false;
    }
    pub fn show(&mut self, device: String, transient: bool, preview: bool) {
        if self.name != device || self.preview != preview {
            self.layers.clear();
        }
        self.transient = transient;
        self.preview = preview;
        self.entered = Some(Instant::now());
        self.leaving = None;
        self.name = device;
        self.next_follow = Instant::now();
        self.next_check = Instant::now();
    }
    pub fn hide(&mut self) {
        if self.entered.is_some() && self.leaving.is_none() {
            self.leaving = Some(Instant::now());
        }
    }
    pub fn active(&self) -> bool {
        self.entered.is_some()
    }
    pub fn is_preview(&self) -> bool {
        self.preview && self.leaving.is_none() && self.active()
    }
    pub fn age(&self) -> f32 {
        self.entered.map_or(0., |v| v.elapsed().as_secs_f32())
    }
    pub fn interval(&self, c: &Config) -> u32 {
        if self.paused {
            // No animation clock. Only check whether the foreground changed.
            return 750;
        }
        if self.leaving.is_some() || self.age() < 0.7 {
            return 33;
        }
        if !self.is_preview()
            && (c.style == Style::Hud
                || (c.style == Style::Border
                    && c.theme != 5
                    && c.motion != Motion::Breathe
                    && self.age() > 1.4))
        {
            return if c.style == Style::Hud { 100 } else { 400 };
        }
        if self.fallback || c.software {
            66
        } else {
            33
        }
    }
    unsafe fn targets(&mut self, c: &Config) -> Vec<usize> {
        if self.monitors.is_empty() {
            return vec![];
        }
        match c.scope {
            Scope::All => (0..self.monitors.len()).collect(),
            Scope::Primary => vec![0],
            Scope::Fixed => vec![self
                .monitors
                .iter()
                .position(|m| m.id == c.monitor)
                .unwrap_or(0)],
            Scope::Cursor => {
                if Instant::now() >= self.next_follow {
                    self.next_follow = Instant::now() + std::time::Duration::from_millis(150);
                    let mut p = POINT::default();
                    if GetCursorPos(&mut p).is_ok() {
                        self.last_cursor = self
                            .monitors
                            .iter()
                            .position(|m| {
                                p.x >= m.full.left
                                    && p.x < m.full.right
                                    && p.y >= m.full.top
                                    && p.y < m.full.bottom
                            })
                            .unwrap_or(0);
                    }
                }
                vec![self.last_cursor.min(self.monitors.len() - 1)]
            }
        }
    }
    pub unsafe fn tick(&mut self, c: &Config) {
        self.advance(c, |screens| fullscreen(screens));
    }

    pub unsafe fn advance(
        &mut self,
        c: &Config,
        foreground: impl FnOnce(&[Screen]) -> Option<bool>,
    ) {
        if c.game == GameMode::Tray {
            if self.active() {
                self.stop();
            }
            return;
        }
        if !self.active() {
            return;
        }
        let age = self.age();
        let exit = self.leaving.map(|t| t.elapsed().as_secs_f32());
        if exit.is_some_and(|t| t >= 0.42)
            || (!c.layer(0) && !c.layer(1) && (!c.layer(2) || !self.transient || age >= 2.22))
        {
            self.stop();
            return;
        }
        let check = Instant::now() >= self.next_check;
        if check {
            // During a focus hand-off there may be no foreground window yet.
            // Do not allocate a new overlay until a desktop is confirmed.
            self.paused = c.game == GameMode::Auto
                && foreground(&self.monitors).unwrap_or(self.paused
                    || (self.layers.is_empty() && self.starter.is_none()));
            self.next_check = Instant::now() + Duration::from_millis(180);
        }
        // Gate every style, software fallback and new USB transitions before
        // allocating a window, initializing D3D, or submitting any draw calls.
        if self.paused {
            self.layers.clear();
            self.gpu = None;
            self.shell = None;
            self.starter = None;
            self.transient = false;
            if self.leaving.is_some() {
                self.stop();
            }
            return;
        }
        let border = c.layer(1);
        if border && self.shell.is_none() {
            self.shell = Some(ShellWatch::new());
        }
        let try_hw = border && !c.software && !self.fallback;
        let targets = self.targets(c);
        if self.starter.is_some() && exit.is_some() {
            self.stop();
            return;
        }
        // GPU initialization can occupy the UI thread for hundreds of ms on
        // hybrid PCs. Submit one frame of the same four strips before starting
        // D3D, keeping them alive until the compositor has a replacement.
        if try_hw && self.gpu.is_none() && self.starter.is_none() && self.layers.is_empty()
            && c.style == Style::Border && targets.len() == 1 && self.transient
            && exit.is_none()
        {
            let screen = &self.monitors[targets[0]];
            if let Ok(mut first) = Border::new(screen, None) {
                let edge = Edge { theme: c.theme, glow: c.glow, width: c.width, motion: c.motion };
                let frame = edge.frame(screen.size(), screen.dpi, timeline(), age, 1.);
                if first.paint(screen, frame, None).is_ok() {
                    self.starter = Some(first);
                    self.next_check = Instant::now();
                    return;
                }
            }
        }
        // Drop at scope exit, including a driver failure or fallback.
        let _first = self.starter.take();
        if try_hw && self.gpu.is_none() {
            match Gpu::new() {
                Ok(gpu) => self.gpu = Some(gpu),
                Err(e) => {
                    self.problem = Some(e.to_string());
                    self.fallback = true;
                }
            }
        }
        if let Err(e) = self.render(c, age, exit, &targets) {
            self.problem = Some(e.to_string());
            self.layers.clear();
            self.gpu = None;
            if try_hw && !self.fallback {
                self.fallback = true;
                if self.render(c, age, exit, &targets).is_ok() {
                    return;
                }
            }
            self.layers.clear();
            self.shell = None;
            self.entered = None;
        }
        if check {
            self.repair();
        }
    }

    pub unsafe fn repair(&self) {
        if let Some(first) = &self.starter {
            first.repair_taskbar();
        }
        for layer in &self.layers {
            if let Some(border) = &layer.border {
                border.repair_taskbar();
            }
        }
    }

    pub fn explorer_changed(&mut self) {
        self.shell = None;
    }

    unsafe fn render(
        &mut self,
        c: &Config,
        age: f32,
        exit: Option<f32>,
        targets: &[usize],
    ) -> Result<()> {
        self.layers.retain(|l| targets.contains(&l.index));
        let time = timeline();
        let fade = |duration: f32| exit.map_or(1., |t| 1. - (t / duration).clamp(0., 1.).powi(2));
        let edge = Edge {
            theme: c.theme,
            glow: c.glow,
            width: c.width,
            motion: c.motion,
        };
        for &index in targets {
            let screen = &self.monitors[index];
            if !self.layers.iter().any(|l| l.index == index) {
                self.layers.push(Layer {
                    index,
                    border: None,
                    pill: None,
                    hud: None,
                });
            }
            let layer = self.layers.iter_mut().find(|l| l.index == index).unwrap();
            if c.layer(1) && fade(0.25) > 0. {
                if layer.border.is_none() {
                    layer.border = Some(Border::new(screen, self.gpu.as_ref())?);
                }
                // Include device/surface initialization in the fade clock.
                let elapsed = self.entered.unwrap().elapsed().as_secs_f32();
                let instant = self.transient && c.style == Style::Border && targets.len() == 1;
                let enter = if instant { 1. } else { 1. - (1. - elapsed.max(0.033) / 0.22).max(0.).powi(2) };
                let alpha = enter * fade(0.25);
                let frame = edge.frame(screen.size(), screen.dpi, time, age, alpha);
                layer
                    .border
                    .as_mut()
                    .unwrap()
                    .paint(screen, frame, self.gpu.as_ref())?;
            } else {
                layer.border = None;
            }
            let label = if self.preview {
                "预览"
            } else {
                &self.machine
            };
            if c.layer(0) {
                if layer.pill.is_none() {
                    layer.pill = Some(Card::new(
                        screen, false, label, &self.name, c.theme, c.acrylic,
                    )?);
                }
                layer.pill.as_ref().unwrap().paint(age, fade(0.42))?;
            }
            if c.layer(2) && self.transient && age < 2.22 {
                if layer.hud.is_none() {
                    layer.hud = Some(Card::new(
                        screen, true, label, &self.name, c.theme, c.acrylic,
                    )?);
                }
                let hud_fade = 1. - ((age - 1.8) / 0.42).clamp(0., 1.).powi(2);
                layer
                    .hud
                    .as_ref()
                    .unwrap()
                    .paint(age, fade(0.42).min(hud_fade))?;
            } else {
                layer.hud = None;
            }
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use windows::Win32::Foundation::RECT;

    #[test]
    fn legacy_settings_and_custom_visibility() {
        let mut cfg: Config = serde_json::from_str(r#"{"style":"Border","theme":5}"#).unwrap();
        assert!(cfg.layer(1) && cfg.layer(3) && !cfg.layer(0) && !cfg.sound);
        cfg.style = Style::All;
        cfg.layers = [false, true, true, false];
        assert!(cfg.layer(1) && cfg.layer(2) && !cfg.layer(0) && !cfg.layer(3));
        let saved = serde_json::to_vec(&cfg).unwrap();
        let loaded: Config = serde_json::from_slice(&saved).unwrap();
        assert_eq!(loaded.layers, cfg.layers);
    }

    #[test]
    fn fullscreen_including_negative_origin_and_spanning() {
        let m = RECT { left: -2560, top: 0, right: 0, bottom: 1440 };
        assert!(covers(m, m));
        assert!(covers(RECT { right: 2560, ..m }, m));
        assert!(!covers(RECT { bottom: 1392, ..m }, m));
        assert!(!covers(RECT { top: 32, ..m }, m));
        assert!(!covers(RECT { left: 0, right: 2560, ..m }, m));
    }

    #[test]
    fn no_render_until_foreground_is_known() {
        unsafe {
            let mut scene = Scene::new();
            scene.show("Test".into(), true, false);
            scene.advance(&Config::default(), |_| None);
            assert!(scene.paused());
            assert_eq!(scene.surfaces(), (0, false));
        }
    }

    #[test]
    fn full_and_tray_block_gpu_and_software_even_at_startup() {
        fn full(_: &[Screen]) -> Option<bool> { Some(true) }
        unsafe {
            let mut scene = Scene::new();
            for software in [true, false] {
                let mut c = Config { style: Style::All, software, ..Config::default() };
                scene.show("Test".into(), true, true);
                scene.advance(&c, full);
                assert!(scene.paused());
                assert_eq!(scene.surfaces(), (0, false));
                assert!(!scene.fallback && scene.problem.is_none());
                assert_eq!(scene.interval(&c), 750);
                scene.hide();
                scene.advance(&c, full);
                assert!(!scene.active());
                c.game = GameMode::Tray;
                scene.show("Test".into(), true, true);
                scene.tick(&c);
                assert!(!scene.active());
                assert_eq!(scene.surfaces(), (0, false));
            }
        }
    }
}
