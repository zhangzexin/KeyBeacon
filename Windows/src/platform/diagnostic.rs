use super::*;
use std::fmt::Write;
use window::{Border, Screen};
use windows::core::s;
use windows::Win32::Graphics::{
    Dwm::DwmFlush,
    Gdi::{GetDC, GetPixel, ReleaseDC},
};

fn record(log: &str) {
    let _ = fs::write(folder().join("diagnostic.txt"), log);
}

pub unsafe fn run() -> Result<()> {
    let _ = fs::create_dir_all(folder());
    let mut log = String::from("KeyBeacon · interactive diagnostics\n");
    record(&log);
    let result = if std::env::args().any(|a| a == "--glass") {
        glass_probe(&mut log)
    } else if std::env::args().any(|a| a == "--benchmark") {
        benchmark(&mut log)
    } else {
        probe(&mut log)
    };
    if let Err(ref e) = result {
        let _ = writeln!(log, "Error: {e}");
    } else {
        log.push_str("Complete\n");
    }
    record(&log);
    Ok(())
}

unsafe fn pump(ms: u64) {
    let start = std::time::Instant::now();
    let mut msg = MSG::default();
    while start.elapsed().as_millis() < ms as u128 {
        while PeekMessageW(&mut msg, None, 0, 0, PM_REMOVE).as_bool() {
            let _ = TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        std::thread::sleep(std::time::Duration::from_millis(5));
    }
}
unsafe fn probe(log: &mut String) -> Result<()> {
    let desk = window::screens();
    let _ = writeln!(log, "Displays: {}", desk.len());
    for monitor in &desk {
        let _ = writeln!(log, "{:?} {:.2}x", monitor.size(), monitor.dpi);
    }
    let Some(first) = desk.first() else {
        return Err(windows::core::Error::new(E_FAIL, "No desktop"));
    };
    let saved = fs::read(folder().join("prototype.json")).ok()
        .and_then(|v| serde_json::from_slice::<Config>(&v).ok()).and_then(|c| c.target);
    let worker = usb::spawn(HWND::default(), saved);
    if let Ok(snapshot) = worker.rx.recv_timeout(std::time::Duration::from_secs(3)) {
        let _ = writeln!(log, "PnP notifications: {}, pinned parent watch: {}",
            !snapshot.polling, snapshot.parent_watch);
        match snapshot.tracker.stable {
            Some(devices) => {
                let _ = writeln!(
                    log,
                    "USB parents: {}, with keyboard: {}",
                    devices.len(),
                    devices.values().filter(|d| d.keyboard).count()
                );
            }
            None => log.push_str("Enumeration unavailable\n"),
        }
    }
    record(log);
    let gpu = match gpu::Gpu::new() {
        Ok(g) => {
            let _ = writeln!(log, "Adapter: {}", g.adapter);
            Some(g)
        }
        Err(e) => {
            let _ = writeln!(log, "D3D11 unavailable: {e}");
            None
        }
    };
    let foreground = GetForegroundWindow();
    let (w, h) = (740, 410);
    let x = (first.work.left + first.work.right - w) / 2;
    let y = (first.work.top + first.work.bottom - h) / 2;
    let bounds = RECT {
        left: x,
        top: y,
        right: x + w,
        bottom: y + h,
    };
    let screen = Screen {
        full: bounds,
        work: bounds,
        dpi: 1.,
        primary: true,
        id: "Sample".into(),
    };
    // The diagnostic surface contains generated colors only, no captured desktop.
    let mut background = window::Bitmap::new(w, h)?;
    for (i, p) in background.pixels().iter_mut().enumerate() {
        let u = (i as i32 % w) as u32;
        let v = (i as i32 / w) as u32;
        *p = 0xff000000 | ((18 + u / 14) << 16) | ((27 + v / 11) << 8) | (56 + u / 13);
    }
    let backdrop = window::Window::new(x, y, w, h, false)?;
    background.present(&backdrop, x, y, 1.)?;
    let model = Edge {
        theme: 5,
        glow: 0.75,
        width: 3.,
        motion: Motion::Breathe,
    };
    let frame = model.frame((w, h), 1., 0.7, 1., 1.);
    for driver in [None, gpu.as_ref()] {
        let mode = if driver.is_some() {
            "D3D11"
        } else {
            "Software"
        };
        if let Err(e) = (|| -> Result<()> {
            let mut border = Border::new(&screen, driver)?;
            border.paint(&screen, frame, driver)?;
            pump(180);
            let _ = DwmFlush();
            // Only check whether known test pixels in our sample changed.
            let dc = GetDC(None);
            let mut max_error = 0;
            let top = strips(w, h, 1.)[0];
            let mut reference = vec![0; (top.w * top.h) as usize];
            frame.software(top, &mut reference);
            for row in 0..22 {
                for col in [row, 120, 370, 570] {
                    let pos = (row * w + col) as usize;
                    let actual = GetPixel(dc, x + col, y + row).0;
                    let fg = reference[pos];
                    let bg = background.pixels()[pos];
                    for k in [0, 8, 16] {
                        let expected = ((fg >> k) & 255u32)
                            + ((bg >> k) & 255u32) * (255 - (fg >> 24)) / 255;
                        max_error = max_error.max(expected.abs_diff((actual >> (16-k)) & 255u32));
                    }
                }
            }
            let _ = writeln!(log, "{mode} 88 sample pixels, max channel error: {max_error}");
            let mut lit = 0;
            let mut through = 0;
            for (a, b) in [(w / 2, 1), (w / 2, h - 2), (1, h / 2), (w - 2, h / 2)] {
                let pixel = GetPixel(dc, x + a, y + b).0;
                if (pixel & 255)
                    .max((pixel >> 8) & 255)
                    .max((pixel >> 16) & 255)
                    > 135
                {
                    lit += 1;
                }
                if !border.contains(WindowFromPoint(POINT { x: x + a, y: y + b })) {
                    through += 1;
                }
            }
            let _ = ReleaseDC(None, dc);
            let _ = writeln!(log, "{mode} lit edges: {lit}/4, click-through: {through}/4");
            let begin = std::time::Instant::now();
            border.conceal();
            let _ = DwmFlush();
            let ms = begin.elapsed().as_millis();
            let dc = GetDC(None);
            let mut clear = 0;
            for (a,b) in [(w/2,1), (w/2,h-2), (1,h/2), (w-2,h/2)] {
                let actual = GetPixel(dc, x+a, y+b).0;
                let expected = background.pixels()[(b*w+a) as usize];
                if [0,8,16].into_iter().all(|k|
                    ((actual >> k) & 255u32).abs_diff((expected >> (16-k)) & 255u32) <= 2)
                {
                    clear += 1;
                }
            }
            let _ = ReleaseDC(None, dc);
            let _ = writeln!(log, "{mode} background restored at first DWM flush: {clear}/4 in {ms}ms");
            if clear != 4 {
                return Err(windows::core::Error::new(E_FAIL, "Edge still visible"));
            }
            Ok(())
        })() {
            let _ = writeln!(log, "{mode} failed: {e}");
        }
    }
    record(log);
    if window::fullscreen(&desk) == Some(false) {
        let mut trial = Border::new(first, gpu.as_ref())?;
        trial.paint(first, model.frame(first.size(), first.dpi, 0.7, 1., 1.), gpu.as_ref())?;
        pump(80);
        let _ = writeln!(log, "Taskbar (behind, lifts, restored): {:?}", trial.test_taskbar());
    }
    let mut pill = card::Card::new(&screen, false, "Windows", "USB Keyboard", 5, true)?;
    let mut hud = card::Card::new(&screen, true, "Windows", "USB Keyboard", 5, true)?;
    for c in [&mut pill, &mut hud] {
        c.paint(1., 1.)?;
        let visible = c.image.pixels().iter().filter(|&&p| p >> 24 > 100).count();
        let _ = writeln!(
            log,
            "Card {}x{} visible={} glass={} through={}",
            c.image.w,
            c.image.h,
            visible,
            c.has_glass(),
            WindowFromPoint(c.center()) != c.window.0
        );
        c.composite(&mut background, x, y);
    }
    pump(300);
    let _ = writeln!(
        log,
        "Foreground unchanged: {}",
        GetForegroundWindow() == foreground
    );
    for strip in strips(w, h, 1.) {
        let mut pixels = vec![0u32; (strip.w * strip.h) as usize];
        frame.software(strip, &mut pixels);
        background.blend(&pixels, strip.w, strip.x, strip.y);
    }
    background.export(&folder().join("sample.bmp"));
    let mut panel = card::panel::sample(&desk)?;
    panel.export(&folder().join("panel.bmp"));
    let _ = writeln!(log, "Panel sample: {}x{}", panel.w, panel.h);
    Ok(())
}
// No desktop, USB access, settings, or tray icon required. Exercise the
// actual shader compiler shipped with Windows, even on a headless CI runner.
pub(super) fn check() -> Result<()> {
    unsafe {
        gpu::compile(s!("vs"), s!("vs_4_0"))?;
        gpu::compile(s!("ps"), s!("ps_4_0"))?;
    }
    Ok(())
}

#[test]
fn compile_shader_model_four() {
    check().unwrap();
}

// Opt-in only. Count successful per-strip Present/UpdateLayeredWindow calls.
// The normal app never writes performance samples to disk.
thread_local! {
    static SUBMITS: std::cell::Cell<u64> = const { std::cell::Cell::new(0) };
}
pub fn submitted() {
    SUBMITS.with(|n| n.set(n.get() + 1));
}
fn submits() -> u64 {
    SUBMITS.with(|n| n.get())
}
unsafe fn cpu_ms() -> Result<f64> {
    use windows::Win32::System::Threading::{GetCurrentProcess, GetProcessTimes};
    let mut t = [FILETIME::default(); 4];
    GetProcessTimes(GetCurrentProcess(), &mut t[0], &mut t[1], &mut t[2], &mut t[3])?;
    let ticks = |v: FILETIME| ((v.dwHighDateTime as u64) << 32) | v.dwLowDateTime as u64;
    Ok((ticks(t[2]) + ticks(t[3])) as f64 / 10_000.)
}

unsafe fn benchmark(log: &mut String) -> Result<()> {
    use std::time::{Duration, Instant};
    let cfg = Config { theme: 5, style: Style::Border, ..Config::default() };
    let mut scene = Scene::new();
    let Some(primary) = scene.monitors.first().cloned() else {
        return Err(windows::core::Error::new(E_FAIL, "No monitor"));
    };
    if window::fullscreen(&scene.monitors) == Some(true) {
        return Err(windows::core::Error::new(E_FAIL, "Close fullscreen before benchmark"));
    }
    let worker = usb::spawn(HWND::default(), None);
    let _ = worker.rx.recv_timeout(Duration::from_secs(3));
    let foreground = GetForegroundWindow();
    let (w, h) = primary.size();
    let _ = writeln!(log, "Test: primary {w}x{h}, simulated fullscreen, USB worker enabled");
    // An invisible HWND, never focused. Only the choice of foreground HWND
    // is injected. Class checks, coordinate mapping and geometry are real.
    let probe = window::Window::new(primary.full.left, primary.full.top, w, h, false)?;
    let fake_game = |screens: &[Screen]| window::covers_monitor(probe.0, screens);
    if fake_game(&scene.monitors) != Some(true) {
        return Err(windows::core::Error::new(E_FAIL, "Fullscreen geometry failed"));
    }
    let cold = Instant::now();
    scene.show("Test".into(), true, false);
    scene.tick(&cfg);
    let _ = writeln!(log, "Cold start to first four strips: {}ms, submissions={}",
        cold.elapsed().as_millis(), submits());
    let _ = DwmFlush();
    let _ = writeln!(log, "First DWM flush: {}ms", cold.elapsed().as_millis());
    scene.tick(&cfg);
    let _ = writeln!(log, "Hardware handoff: {}ms", cold.elapsed().as_millis());
    let _ = writeln!(log, "Initial layers/GPU: {:?}, fallback={}", scene.surfaces(), scene.fallback);
    record(log);
    let mut msg = MSG::default();
    for (phase, seconds) in [("desktop", 4), ("paused", 20)] {
        if phase == "paused" {
            // Enter through the same gate and throttle as the real app. Include
            // the release in the transition, not the steady-state sample.
            let transition = Instant::now();
            while !scene.paused() && transition.elapsed() < Duration::from_secs(1) {
                std::thread::sleep(Duration::from_millis(33));
                scene.advance(&cfg, fake_game);
            }
            worker.set_low_power(scene.paused());
            let _ = writeln!(log, "Transition: {}ms, layers/GPU: {:?}",
                transition.elapsed().as_millis(), scene.surfaces());
            record(log);
            if !scene.paused() {
                return Err(windows::core::Error::new(E_FAIL, "Pause failed"));
            }
        }
        let start = Instant::now();
        let initial = submits();
        let cpu = cpu_ms()?;
        let mut checks = 0;
        while start.elapsed() < Duration::from_secs(seconds) {
            std::thread::sleep(Duration::from_millis(scene.interval(&cfg) as u64));
            while PeekMessageW(&mut msg, None, 0, 0, PM_REMOVE).as_bool() {
                let _ = TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
            while worker.rx.try_recv().is_ok() {
                checks += 1;
            }
            if phase == "paused" {
                scene.advance(&cfg, fake_game);
            } else {
                scene.tick(&cfg);
            }
        }
        let elapsed = start.elapsed().as_secs_f64();
        let _ = writeln!(log, "{phase}: {elapsed:.3}s, CPU={:.3}ms, surface submissions={}, USB snapshots={checks}",
            cpu_ms()? - cpu, submits() - initial);
        record(log);
    }
    let baseline = submits();
    std::thread::sleep(Duration::from_millis(210));
    scene.tick(&cfg);
    let _ = writeln!(log, "Resume layers/GPU: {:?}, surface submissions={}", scene.surfaces(), submits() - baseline);
    let tray = Config { game: GameMode::Tray, ..cfg };
    scene.tick(&tray);
    let before = submits();
    scene.show("Test".into(), true, true);
    scene.tick(&tray);
    let _ = writeln!(log, "Tray preview: active={}, layers/GPU={:?}, submissions={}",
        scene.active(), scene.surfaces(), submits() - before);
    let _ = writeln!(log, "Foreground unchanged: {}", GetForegroundWindow() == foreground);
    Ok(())
}

// Only for --diagnose --glass. The desktop sample is completely covered
// by an opaque test surface. The panel pixels are submitted exactly once.
unsafe fn glass_probe(log: &mut String) -> Result<()> {
    use window::{Bitmap, Window};
    let list = window::screens();
    let Some(m) = list.first() else {
        return Err(windows::core::Error::new(E_FAIL, "No desktop"));
    };
    if window::fullscreen(&list) == Some(true) {
        return Err(windows::core::Error::new(E_FAIL, "Close fullscreen before glass test"));
    }
    let (w, h) = (620, 660);
    if m.size().0 < w || m.size().1 < h {
        return Err(windows::core::Error::new(E_FAIL, "Test area unavailable"));
    }
    let x = (m.work.left + m.work.right - w) / 2;
    let y = (m.work.top + m.work.bottom - h) / 2;
    let mut bg = Bitmap::new(w,h)?;
    let base = Window::new(x,y,w,h,false)?;
    let fg = GetForegroundWindow();
    let rgb = |v: u32| [v & 255, (v >> 8) & 255, (v >> 16) & 255];
    let cyan = 0xff0cdce6;
    let red = 0xfff83f54;
    bg.pixels().fill(red);
    bg.present(&base,x,y,1.)?;
    let image = card::panel::test_surface(&list,1.)?;
    let (l,t) = (x+(w-image.w)/2, y+(h-image.h)/2);
    let _ = writeln!(log, "System transparency enabled: {}", glass::effects_enabled());
    if !glass::effects_enabled() {
        return Err(windows::core::Error::new(E_FAIL, "System effects disabled"));
    }
    let glass = glass::Backdrop::new(l,t,image.w,image.h,18.)?;
    let face = Window::new(l,t,image.w,image.h,false)?;
    image.present(&face,l,t,1.)?;
    glass.show(face.0)?;
    pump(350);
    let mut values = Vec::new();
    for phase in 0..3 {
        for row in bg.pixels().chunks_exact_mut(w as usize) {
            for (i,p) in row.iter_mut().enumerate() {
                *p = if phase == 1 || phase == 2 && i % 8 < 4 { cyan } else { red };
            }
        }
        bg.present(&base,x,y,1.)?;
        pump(140);
        let _ = DwmFlush();
        let dc = GetDC(None);
        let mut inside = Vec::new();
        let mut outside = Vec::new();
        // y = 72 is the gap between the first two modules.
        for i in 0..16 {
            inside.push(rgb(GetPixel(dc,l+150+i,t+72).0));
            outside.push(rgb(GetPixel(dc,x+46+i,t+72).0));
        }
        let _ = ReleaseDC(None,dc);
        let contrast = |v: &Vec<[u32;3]>| {
            let r = v.iter().map(|c| c[0]);
            r.clone().max().unwrap() - r.min().unwrap()
        };
        let mean: [u32;3] = std::array::from_fn(|k| inside.iter().map(|p| p[k]).sum::<u32>()/16);
        let _ = writeln!(log, "Phase {phase}: inner RGB={mean:?}, red range inside={} outside={}",
            contrast(&inside), contrast(&outside));
        values.push((mean, contrast(&inside), contrast(&outside)));
    }
    let delta = values[0].0[0].abs_diff(values[1].0[0]);
    let blur = values[2].1 < 12 && values[2].2 > 180;
    let _ = writeln!(log, "Backdrop response={delta}/255, blurred={blur}, foreground stable={}",
        GetForegroundWindow()==fg);
    record(log);
    if std::env::args().any(|a| a == "--motion") {
        // Move colored panes and sharp lines behind a stationary control panel.
        // The host brush must update even when the controls never repaint.
        let _ = SetWindowTextW(base.0, w!("KeyBeacon material test"));
        let start = std::time::Instant::now();
        while start.elapsed().as_secs_f32() < 5.5 {
            let elapsed = start.elapsed().as_secs_f32();
            let dx = 185. * (elapsed * 1.8 - 1.3).sin();
            for (row, line) in bg.pixels().chunks_exact_mut(w as usize).enumerate() {
                for (i,p) in line.iter_mut().enumerate() {
                    let u = i as f32 - 310. + dx + row as f32 * 0.37 - 125.;
                    let v = row as f32 / h as f32;
                    let base = if u < -150. { [34., 62., 157.] }
                        else if u < 0. { [4., 197., 189.] }
                        else if u < 125. { [239., 88., 83.] }
                        else { [133., 49., 189.] };
                    let light = if (u.floor() as i32).rem_euclid(36) < 2 { 0.26 } else { 0. };
                    let [r,g,b] = base.map(|n| (n * (1. - 0.38*v) + 225.*light) as u8);
                    *p = u32::from_le_bytes([b,g,r,255]);
                }
            }
            bg.present(&base,x,y,1.)?;
            pump(25);
        }
    }
    if delta < 42 || !blur {
        return Err(windows::core::Error::new(E_FAIL, "Insufficient translucency or blur"));
    }
    Ok(())
}
