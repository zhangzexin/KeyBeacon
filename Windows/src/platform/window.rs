use super::{gpu::*, instance};
use crate::visual::{strips, Frame, Strip};
use windows::{
    core::{w, Error, Result},
    Win32::{
        Foundation::*,
        Graphics::{Dwm::*, Gdi::*},
        UI::{Accessibility::*, Controls::MARGINS, HiDpi::*, WindowsAndMessaging::*},
    },
};

#[derive(Clone, PartialEq)]
pub struct Screen {
    pub id: String,
    pub full: RECT,
    pub work: RECT,
    pub dpi: f32,
    pub primary: bool,
}
impl Screen {
    pub fn size(&self) -> (i32, i32) {
        (
            self.full.right - self.full.left,
            self.full.bottom - self.full.top,
        )
    }
}
unsafe extern "system" fn monitor(
    h: HMONITOR,
    _: HDC,
    _: *mut RECT,
    data: LPARAM,
) -> windows::core::BOOL {
    let screens = &mut *(data.0 as *mut Vec<Screen>);
    let mut info = MONITORINFOEXW::default();
    info.monitorInfo.cbSize = std::mem::size_of_val(&info) as _;
    if GetMonitorInfoW(h, std::ptr::from_mut(&mut info).cast()).as_bool() {
        let (mut x, mut y) = (96, 96);
        let _ = GetDpiForMonitor(h, MDT_EFFECTIVE_DPI, &mut x, &mut y);
        let m = info.monitorInfo;
        screens.push(Screen {
            id: String::from_utf16_lossy(&info.szDevice)
                .trim_end_matches('\0')
                .into(),
            full: m.rcMonitor,
            work: m.rcWork,
            dpi: x.max(96) as f32 / 96.,
            primary: m.dwFlags & 1 != 0,
        });
    }
    true.into()
}
pub unsafe fn screens() -> Vec<Screen> {
    let mut list = Vec::<Screen>::new();
    let _ = EnumDisplayMonitors(
        None,
        None,
        Some(monitor),
        LPARAM(std::ptr::from_mut(&mut list) as isize),
    );
    list.sort_by_key(|s| !s.primary);
    list
}

unsafe fn class_is(h: HWND, names: &[&str]) -> bool {
    let mut class = [0u16; 96];
    let len = GetClassNameW(h, &mut class) as usize;
    names.iter().any(|name| class[..len].iter().copied().eq(name.encode_utf16()))
}

// Use the client area, not the outer frame of a maximized desktop app.
pub unsafe fn client_area(h: HWND) -> Option<RECT> {
    let mut area = RECT::default();
    GetClientRect(h, &mut area).ok()?;
    let mut origin = POINT::default();
    if !ClientToScreen(h, &mut origin).as_bool() {
        return None;
    }
    area.left += origin.x;
    area.top += origin.y;
    area.right += origin.x;
    area.bottom += origin.y;
    Some(area)
}
pub fn covers(area: RECT, screen: RECT) -> bool {
    area.left <= screen.left + 1 && area.top <= screen.top + 1
        && area.right >= screen.right - 1 && area.bottom >= screen.bottom - 1
}
pub unsafe fn fullscreen(monitors: &[Screen]) -> Option<bool> {
    let h = GetForegroundWindow();
    if h.is_invalid() {
        return None; // Keep the previous state while focus is in transit.
    }
    covers_monitor(h, monitors)
}
pub unsafe fn covers_monitor(h: HWND, monitors: &[Screen]) -> Option<bool> {
    if class_is(h, &[
        "Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd",
        "TopLevelWindowForOverflowXamlIsland", "XamlExplorerHostIslandWindow",
        "NotifyIconOverflowWindow", "KeyBeaconPanel",
    ])
        || IsIconic(h).as_bool()
    {
        return Some(false);
    }
    let area = client_area(h)?;
    Some(monitors.iter().any(|m| covers(area, m.full)))
}

// Listen only to the taskbar process, on our own UI thread. No DLL or
// keyboard/mouse hooks. The registration lives only while a border exists.
pub struct ShellWatch(Vec<HWINEVENTHOOK>);
impl ShellWatch {
    pub unsafe fn new() -> Self {
        unsafe extern "system" fn changed(
            _: HWINEVENTHOOK, _: u32, _: HWND, _: i32, _: i32, _: u32, _: u32,
        ) {
            super::APP.with(|cell| {
                let Ok(guard) = cell.try_borrow() else { return };
                if let Some(app) = guard.as_ref() {
                    if !app.repair_queued.replace(true) {
                        let _ = PostMessageW(Some(app.hwnd), super::WM_REPAIR, WPARAM(0), LPARAM(0));
                    }
                }
            });
        }
        let mut result = Self(Vec::new());
        if let Ok(h) = FindWindowW(w!("Shell_TrayWnd"), None) {
            let mut pid = 0;
            GetWindowThreadProcessId(h, Some(&mut pid));
            if pid != 0 {
                for event in [EVENT_SYSTEM_FOREGROUND, EVENT_OBJECT_SHOW, EVENT_OBJECT_REORDER] {
                    let watch = SetWinEventHook(event, event, None, Some(changed), pid, 0,
                        WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
                    if !watch.is_invalid() {
                        result.0.push(watch);
                    }
                }
            }
        }
        result
    }
}
impl Drop for ShellWatch {
    fn drop(&mut self) {
        for watch in self.0.drain(..) {
            unsafe { let _ = UnhookWinEvent(watch); }
        }
    }
}

pub struct Window(pub HWND);
impl Drop for Window {
    fn drop(&mut self) {
        unsafe {
            let _ = DestroyWindow(self.0);
        }
    }
}
impl Window {
    pub unsafe fn new(x: i32, y: i32, w: i32, h: i32, composition: bool) -> Result<Self> {
        let mut flags =
            WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT | WS_EX_LAYERED | WS_EX_TOPMOST;
        if composition {
            flags |= WS_EX_NOREDIRECTIONBITMAP;
        }
        let window = Self(CreateWindowExW(
            flags,
            w!("KeyBeaconOverlay"),
            w!("KeyBeacon"),
            WS_POPUP,
            x,
            y,
            w,
            h,
            None,
            None,
            Some(instance()),
            None,
        )?);
        if composition {
            SetLayeredWindowAttributes(window.0, COLORREF(0), 255, LWA_ALPHA)?;
        }
        Ok(window)
    }
    pub unsafe fn show(&self) {
        if !IsWindowVisible(self.0).as_bool() {
            let _ = ShowWindow(self.0, SW_SHOWNOACTIVATE);
        }
    }
    pub unsafe fn glass(x: i32, y: i32, w: i32, h: i32, r: i32) -> Result<Self> {
        let panel = Self::new(x, y, w, h, false)?;
        let v = DWMSBT_TRANSIENTWINDOW;
        DwmSetWindowAttribute(
            panel.0,
            DWMWA_SYSTEMBACKDROP_TYPE,
            std::ptr::from_ref(&v).cast(),
            4,
        )?;
        DwmExtendFrameIntoClientArea(
            panel.0,
            &MARGINS {
                cxLeftWidth: -1,
                cxRightWidth: -1,
                cyTopHeight: -1,
                cyBottomHeight: -1,
            },
        )?;
        let region = CreateRoundRectRgn(0, 0, w + 1, h + 1, r * 2, r * 2);
        if region.is_invalid() {
            return Err(Error::from_win32());
        }
        if SetWindowRgn(panel.0, Some(region), false) == 0 {
            let _ = DeleteObject(region.into());
            return Err(Error::from_win32());
        }
        SetLayeredWindowAttributes(panel.0, COLORREF(0), 255, LWA_ALPHA)?;
        Ok(panel)
    }
}

pub struct Bitmap {
    pub dc: HDC,
    pub bitmap: HBITMAP,
    prior: HGDIOBJ,
    ptr: *mut u32,
    pub w: i32,
    pub h: i32,
}
impl Bitmap {
    pub unsafe fn new(w: i32, h: i32) -> Result<Self> {
        let mut bits = std::ptr::null_mut();
        let info = BITMAPINFO {
            bmiHeader: BITMAPINFOHEADER {
                biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
                biWidth: w,
                biHeight: -h,
                biPlanes: 1,
                biBitCount: 32,
                biCompression: BI_RGB.0,
                ..Default::default()
            },
            ..Default::default()
        };
        let bitmap = CreateDIBSection(None, &info, DIB_RGB_COLORS, &mut bits, None, 0)?;
        let dc = CreateCompatibleDC(None);
        if dc.is_invalid() {
            let _ = DeleteObject(bitmap.into());
            return Err(Error::from_win32());
        }
        let prior = SelectObject(dc, bitmap.into());
        if prior.is_invalid() {
            let err = Error::from_win32();
            let _ = DeleteDC(dc);
            let _ = DeleteObject(bitmap.into());
            return Err(err);
        }
        Ok(Self {
            dc,
            bitmap,
            prior,
            ptr: bits.cast(),
            w,
            h,
        })
    }
    pub unsafe fn deselect(&self) {
        SelectObject(self.dc, self.prior);
    }
    pub fn pixels(&mut self) -> &mut [u32] {
        unsafe { std::slice::from_raw_parts_mut(self.ptr, (self.w * self.h) as usize) }
    }
    pub unsafe fn present(&self, window: &Window, x: i32, y: i32, opacity: f32) -> Result<()> {
        let blend = BLENDFUNCTION {
            BlendOp: AC_SRC_OVER as u8,
            BlendFlags: 0,
            SourceConstantAlpha: (opacity.clamp(0., 1.) * 255.).round() as u8,
            AlphaFormat: AC_SRC_ALPHA as u8,
        };
        UpdateLayeredWindow(
            window.0,
            None,
            Some(&POINT { x, y }),
            Some(&SIZE {
                cx: self.w,
                cy: self.h,
            }),
            Some(self.dc),
            Some(&POINT::default()),
            COLORREF(0),
            Some(&blend),
            ULW_ALPHA,
        )?;
        super::diagnostic::submitted();
        window.show();
        Ok(())
    }
}
impl Drop for Bitmap {
    fn drop(&mut self) {
        unsafe {
            self.deselect();
            let _ = DeleteObject(self.bitmap.into());
            let _ = DeleteDC(self.dc);
        }
    }
}

enum Backend {
    Composition(Surface),
    Software(Bitmap),
}
pub struct Border {
    parts: Vec<(Strip, Backend, Window)>,
}
impl Border {
    pub unsafe fn new(screen: &Screen, gpu: Option<&Gpu>) -> Result<Self> {
        let (w, h) = screen.size();
        let mut parts = vec![];
        for s in strips(w, h, screen.dpi) {
            let window = Window::new(
                screen.full.left + s.x,
                screen.full.top + s.y,
                s.w,
                s.h,
                gpu.is_some(),
            )?;
            let backend = match gpu {
                Some(g) => Backend::Composition(g.surface(window.0, s)?),
                None => Backend::Software(Bitmap::new(s.w, s.h)?),
            };
            parts.push((s, backend, window));
        }
        Ok(Self { parts })
    }
    pub unsafe fn paint(&mut self, screen: &Screen, frame: Frame, gpu: Option<&Gpu>) -> Result<()> {
        for (s, backend, window) in &mut self.parts {
            match backend {
                Backend::Composition(surface) => {
                    gpu.unwrap().present(surface, *s, frame)?;
                    window.show();
                }
                Backend::Software(bitmap) => {
                    frame.software(*s, bitmap.pixels());
                    bitmap.present(window, screen.full.left + s.x, screen.full.top + s.y, 1.)?;
                }
            }
        }
        Ok(())
    }
}
impl Bitmap {
    pub fn blend(&mut self, input: &[u32], stride: i32, x: i32, y: i32) {
        let (w, h) = (self.w, self.h);
        let dest = self.pixels();
        for (n, &src) in input.iter().enumerate() {
            let (a, b) = (x + n as i32 % stride, y + n as i32 / stride);
            if a < 0 || b < 0 || a >= w || b >= h {
                continue;
            }
            let dst = &mut dest[(b * w + a) as usize];
            let mix = |shift: u32| {
                (((src >> shift) & 255) + ((*dst >> shift) & 255) * (255 - (src >> 24)) / 255)
                    .min(255)
            };
            *dst = 0xff000000 | (mix(16) << 16) | (mix(8) << 8) | mix(0);
        }
    }
    pub fn export(&mut self, path: &std::path::Path) {
        let n = (self.w * self.h * 4) as u32;
        let mut bytes = b"BM".to_vec();
        for v in [
            54 + n,
            0,
            54,
            40,
            self.w as u32,
            (-self.h) as u32,
            0x00200001,
            0,
            n,
            0,
            0,
            0,
            0,
        ] {
            bytes.extend(v.to_le_bytes());
        }
        for v in self.pixels() {
            bytes.extend(v.to_le_bytes());
        }
        let _ = std::fs::write(path, bytes);
    }
}
impl Border {
    // Repair only strips that the shell actually overtook. Snapshot the order
    // before moving anything. Never activate a window or change the taskbar.
    pub unsafe fn repair_taskbar(&self) -> usize {
        let mut next = GetTopWindow(None);
        let mut tasks = Vec::new();
        let mut lift = Vec::new();
        let mut found = 0;
        for _ in 0..128 {
            let Ok(h) = next else { break };
            if self.contains(h) {
                let mut r = RECT::default();
                if !tasks.is_empty() && GetWindowRect(h, &mut r).is_ok()
                    && tasks.iter().any(|bar: &RECT| {
                        bar.left < r.right && r.left < bar.right
                            && bar.top < r.bottom && r.top < bar.bottom
                    })
                {
                    lift.push(h);
                }
                found += 1;
                if found == self.parts.len() {
                    break;
                }
            } else if IsWindowVisible(h).as_bool()
                && class_is(h, &["Shell_TrayWnd", "Shell_SecondaryTrayWnd"])
            {
                let mut r = RECT::default();
                if GetWindowRect(h, &mut r).is_ok() {
                    tasks.push(r);
                }
            }
            next = GetWindow(h, GW_HWNDNEXT);
        }
        let mut raised = 0;
        for h in lift {
            if SetWindowPos(h, Some(HWND_TOPMOST), 0, 0, 0, 0,
                SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER).is_ok()
            {
                raised += 1;
            }
        }
        raised
    }
    // Diagnostic only. Simulate Explorer raising its bar by placing our own
    // bottom strip directly behind it, without clicking or focusing the shell.
    pub unsafe fn test_taskbar(&self) -> Result<(bool, usize, bool)> {
        let bar = FindWindowW(w!("Shell_TrayWnd"), None)?;
        let bottom = self.parts[1].2.0;
        let above = || {
            let mut next = GetTopWindow(None);
            for _ in 0..128 {
                let Ok(h) = next else { break };
                if h == bar || h == bottom {
                    return Some(h == bottom);
                }
                next = GetWindow(h, GW_HWNDNEXT);
            }
            None
        };
        SetWindowPos(bottom, Some(bar), 0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER)?;
        let behind = above() == Some(false);
        let raised = self.repair_taskbar();
        Ok((behind, raised, above() == Some(true)))
    }
    pub unsafe fn conceal(&self) {
        // Withdraw every HWND before releasing any swap chain. Tearing down
        // the device can block on the driver or the desktop compositor.
        for (_, _, window) in &self.parts {
            let _ = ShowWindow(window.0, SW_HIDE);
        }
    }
    pub fn contains(&self, h: HWND) -> bool {
        self.parts.iter().any(|(_, _, w)| w.0 == h)
    }
}
