//! A desktop host backdrop is sampled by the Windows compositor. Only the
//! foreground controls use the CPU bitmap. No screen capture or redraw loop.
use super::{instance, window::Window};
use std::cell::RefCell;
use windows::{
    core::{w, Interface, Result},
    System::{DispatcherQueue, DispatcherQueueController},
    UI::{
        Composition::{Compositor, Desktop::DesktopWindowTarget, SpriteVisual},
        ViewManagement::{AccessibilitySettings, UISettings},
    },
    Win32::{
        Foundation::HWND,
        Graphics::Dwm::{DwmSetWindowAttribute, DWMWA_USE_HOSTBACKDROPBRUSH},
        System::WinRT::{
            Composition::ICompositorDesktopInterop, CreateDispatcherQueueController,
            DispatcherQueueOptions, DQTAT_COM_NONE, DQTYPE_THREAD_CURRENT,
        },
        UI::WindowsAndMessaging::*,
    },
};
use windows_numerics::Vector2;

thread_local! {
    static QUEUE: RefCell<Option<DispatcherQueueController>> = const { RefCell::new(None) };
}

unsafe fn dispatcher() -> Result<()> {
    if DispatcherQueue::GetForCurrentThread().is_ok() {
        return Ok(());
    }
    let controller = CreateDispatcherQueueController(DispatcherQueueOptions {
        dwSize: std::mem::size_of::<DispatcherQueueOptions>() as u32,
        threadType: DQTYPE_THREAD_CURRENT,
        // The existing UI thread already initialized COM as STA. Only a
        // dedicated dispatcher thread may specify its apartment type.
        apartmentType: DQTAT_COM_NONE,
    })?;
    QUEUE.with(|q| q.replace(Some(controller)));
    Ok(())
}

pub fn effects_enabled() -> bool {
    UISettings::new().and_then(|ui| ui.AdvancedEffectsEnabled()).unwrap_or(false)
        && !AccessibilitySettings::new().and_then(|ui| ui.HighContrast()).unwrap_or(true)
}

pub unsafe fn shutdown() {
    if let Some(controller) = QUEUE.with(|q| q.take()) {
        // An attached queue drains on this thread. Keep dispatching until
        // shutdown completes, with a bounded exit in case Windows is closing.
        if let Ok(done) = controller.ShutdownQueueAsync() {
            let mut msg = MSG::default();
            let stop = std::time::Instant::now() + std::time::Duration::from_secs(1);
            while std::time::Instant::now() < stop && done.Status().is_ok_and(|s| s.0 == 0) {
                if PeekMessageW(&mut msg, None, 0, 0, PM_REMOVE).as_bool() {
                    let _ = TranslateMessage(&msg);
                    DispatchMessageW(&msg);
                } else {
                    std::thread::sleep(std::time::Duration::from_millis(2));
                }
            }
        }
    }
}

pub struct Backdrop {
    visual: SpriteVisual,
    target: DesktopWindowTarget,
    _compositor: Compositor,
    window: Window,
}
impl Backdrop {
    pub unsafe fn new(x: i32, y: i32, width: i32, height: i32, radius: f32) -> Result<Self> {
        dispatcher()?;
        let window = Window(CreateWindowExW(
            WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT | WS_EX_TOPMOST
                | WS_EX_NOREDIRECTIONBITMAP,
            w!("KeyBeaconOverlay"), w!("KeyBeacon"), WS_POPUP,
            x, y, width, height, None, None, Some(instance()), None,
        )?);
        let enable = 1i32;
        DwmSetWindowAttribute(
            window.0, DWMWA_USE_HOSTBACKDROPBRUSH,
            std::ptr::from_ref(&enable).cast(), std::mem::size_of_val(&enable) as u32,
        )?;
        let compositor = Compositor::new()?;
        let interop: ICompositorDesktopInterop = compositor.cast()?;
        let target = interop.CreateDesktopWindowTarget(window.0, true)?;
        let visual = compositor.CreateSpriteVisual()?;
        let size = Vector2 { X: width as f32, Y: height as f32 };
        visual.SetSize(size)?;
        let geometry = compositor.CreateRoundedRectangleGeometry()?;
        geometry.SetSize(size)?;
        geometry.SetCornerRadius(Vector2 { X: radius, Y: radius })?;
        visual.SetClip(&compositor.CreateGeometricClipWithGeometry(&geometry)?)?;
        visual.SetBrush(&compositor.CreateHostBackdropBrush()?)?;
        target.SetRoot(&visual)?;
        Ok(Self { visual, target, _compositor: compositor, window })
    }

    pub unsafe fn show(&self, foreground: HWND) -> Result<()> {
        SetWindowPos(self.window.0, Some(foreground), 0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER | SWP_SHOWWINDOW)
    }

    pub fn fade(&self, alpha: f32) {
        let _ = self.visual.SetOpacity(alpha);
    }
}
impl Drop for Backdrop {
    fn drop(&mut self) {
        // A panel can be replaced during a DPI or layout change. Detach
        // the tree before its HWND and dispatcher go away.
        let _ = self.target.SetRoot(None::<&windows::UI::Composition::Visual>);
        let _ = self.target.Close();
        let _ = self.visual.Close();
    }
}
