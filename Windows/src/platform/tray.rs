use super::*;
use window::Bitmap;
use windows::Win32::{Graphics::Gdi::*, UI::Shell::*};

#[derive(Clone)]
pub enum Action {
    None,
    Preview,
    Style(Style),
    Theme(usize),
    Width(f32),
    Glow(f32),
    Motion(Motion),
    Screen(Scope, String),
    Pin(Option<Device>),
    Learn,
    Clear,
    Game(GameMode),
    Layer(usize),
    Sound,
    Startup(bool),
    Software,
    Glass,
    Quit,
}
struct Menu(HMENU, Vec<Action>);
impl Menu {
    unsafe fn item(&mut self, menu: HMENU, text: &str, action: Action, checked: bool) {
        let mut flags = MF_STRING;
        if checked {
            flags |= MF_CHECKED;
        }
        if matches!(action, Action::None) {
            flags |= MF_GRAYED;
        }
        self.1.push(action);
        let _ = AppendMenuW(
            menu,
            flags,
            self.1.len(),
            PCWSTR(wide(&text.replace('&', "&&")).as_ptr()),
        );
    }
    unsafe fn sub(&self, text: &str) -> Result<HMENU> {
        let m = CreatePopupMenu()?;
        AppendMenuW(self.0, MF_POPUP, m.0 as usize, PCWSTR(wide(text).as_ptr()))?;
        Ok(m)
    }
    unsafe fn line(&self) {
        let _ = AppendMenuW(self.0, MF_SEPARATOR, 0, None);
    }
}
impl Drop for Menu {
    fn drop(&mut self) {
        unsafe {
            let _ = DestroyMenu(self.0);
        }
    }
}
impl App {
    fn status(&self) -> String {
        let tracker = &self.state.tracker;
        if self.state.error {
            return "USB 扫描失败 · 自动重试中".into();
        }
        if tracker.stable.is_none() {
            return "正在检查 USB 设备…".into();
        }
        if tracker.learning_until.is_some() {
            return "识别中 · 请将键盘切走再切回".into();
        }
        if tracker.target.is_none() {
            return if !tracker.candidates.is_empty() {
                "发现切换设备 · 点击确认"
            } else {
                "待识别 · 请选择切换键盘"
            }
            .into();
        }
        format!(
            "{} · {}",
            if tracker.online() {
                "已切入"
            } else {
                "已切走"
            },
            self.device_name()
        )
    }
    unsafe fn menu(&mut self) -> Result<Menu> {
        let root = CreatePopupMenu()?;
        let mut m = Menu(root, vec![]);
        let c = &self.config;
        m.item(root, &self.status(), Action::None, false);
        if self.save_error {
            m.item(root, "未能保存设置", Action::None, false);
        }
        if self.state.polling {
            m.item(root, "正在使用定时设备检测", Action::None, false);
        }
        if self.scene.problem.is_some() {
            m.item(
                root,
                if self.scene.fallback {
                    "图形驱动不可用 · 已切换软件绘制"
                } else {
                    "绘制异常 · 请重新预览"
                },
                Action::None,
                false,
            );
        }
        m.line();
        if c.game == GameMode::Tray {
            m.item(root, "仅托盘 · 已停用预览", Action::None, false);
        } else {
            m.item(root, "预览当前效果　3 秒", Action::Preview, false);
        }
        for (style, name) in [
            (Style::Pill, "顶部胶囊"),
            (Style::Border, "贴边流光"),
            (Style::Hud, "居中 HUD"),
            (Style::All, "自由组合"),
        ] {
            m.item(root, name, Action::Style(style), c.style == style);
        }
        let themes = m.sub("主题色")?;
        for (i, label) in ["翡翠", "蓝色", "紫罗兰", "琥珀", "玫红", "极光 Aurora"]
            .iter()
            .enumerate()
        {
            m.item(themes, label, Action::Theme(i), c.theme == i);
        }
        let edge = m.sub("边框细节")?;
        for (motion, name) in [
            (Motion::Breathe, "呼吸"),
            (Motion::Static, "常亮"),
            (Motion::Pulse, "切入脉冲"),
        ] {
            m.item(edge, name, Action::Motion(motion), c.motion == motion);
        }
        for w in [1.5, 2., 3., 4., 6., 8.] {
            m.item(
                edge,
                &format!("线宽　{w} pt"),
                Action::Width(w),
                c.width == w,
            );
        }
        for g in [0, 25, 50, 70, 75, 100] {
            let value = g as f32 / 100.;
            m.item(
                edge,
                &format!("柔光　{g}%"),
                Action::Glow(value),
                c.glow == value,
            );
        }
        let games = m.sub("游戏与性能")?;
        for (mode, name) in [
            (GameMode::Auto, "全屏时暂停所有屏幕的特效（推荐）"),
            (GameMode::Tray, "仅托盘 · 窗口化游戏也停绘"),
            (GameMode::Always, "始终显示"),
        ] {
            m.item(games, name, Action::Game(mode), c.game == mode);
        }
        let screens = m.sub("显示器")?;
        for (scope, name) in [
            (Scope::Primary, "主显示器"),
            (Scope::All, "全部显示器"),
            (Scope::Cursor, "跟随鼠标"),
        ] {
            m.item(
                screens,
                name,
                Action::Screen(scope, String::new()),
                c.scope == scope,
            );
        }
        for (i, s) in self.scene.monitors.iter().enumerate() {
            let (w, h) = s.size();
            m.item(
                screens,
                &format!("指定屏幕 {}　{w} × {h}　{}%", i + 1, (s.dpi * 100.).round()),
                Action::Screen(Scope::Fixed, s.id.clone()),
                c.scope == Scope::Fixed && c.monitor == s.id,
            );
        }
        m.line();
        m.item(root, "识别切换器　15 秒", Action::Learn, false);
        let t = &self.state.tracker;
        if let Some(devices) = &t.stable {
            for (i, d) in devices.values().enumerate() {
                let selected = t.target.as_ref().is_some_and(|p| p.id == d.id);
                let kind = if d.keyboard { "键盘" } else { "鼠标" };
                let hint = if t.candidates.contains_key(&d.id) {
                    "★ 已切换　"
                } else {
                    ""
                };
                let text = format!(
                    "{hint}{kind} {}　{}",
                    i + 1,
                    d.name.chars().take(38).collect::<String>()
                );
                m.item(root, &text, Action::Pin(Some(d.clone())), selected);
            }
            if devices.is_empty() {
                m.item(root, "未发现 USB 键鼠", Action::None, false);
            }
        }
        if t.target.is_some() {
            m.item(root, "取消固定设备", Action::Clear, false);
        }
        m.line();
        m.item(root, "切入时播放系统提示音", Action::Sound, c.sound);
        match startup::status() {
            Ok(startup::Status::On) => m.item(root, "开机自动启动", Action::Startup(false), true),
            Ok(startup::Status::Off) => m.item(root, "开机自动启动", Action::Startup(true), false),
            Ok(startup::Status::Conflict) => {
                m.item(root, "开机自动启动 · 同名启动项冲突", Action::None, false);
            }
            Err(_) => m.item(root, "开机自动启动 · 无法读取", Action::None, false),
        }
        m.item(root, "软件绘制边框", Action::Software, c.software);
        m.item(root, "系统毛玻璃", Action::Glass, c.acrylic);
        m.item(root, "退出 KeyBeacon", Action::Quit, false);
        self.actions = std::mem::take(&mut m.1);
        Ok(m)
    }
    pub(super) unsafe fn act(&mut self, id: usize) {
        let Some(a) = self.actions.get(id.wrapping_sub(1)).cloned() else {
            return;
        };
        self.perform(a);
    }
    pub(super) unsafe fn perform(&mut self, a: Action) {
        let c = &mut self.config;
        match a {
            Action::None => return,
            Action::Preview => {
                self.preview();
                return;
            }
            Action::Learn => {
                let _ = self.worker.tx.send(usb::Command::Learn);
                return;
            }
            Action::Pin(d) => {
                let _ = self.worker.tx.send(usb::Command::Pin(d));
                return;
            }
            Action::Clear => {
                let _ = self.worker.tx.send(usb::Command::Pin(None));
                return;
            }
            Action::Style(s) => c.style = s,
            Action::Layer(i) => {
                c.style = Style::All;
                c.layers[i] = !c.layers[i];
            }
            Action::Sound => {
                c.sound = !c.sound;
                self.save();
                return;
            }
            Action::Theme(v) => c.theme = v,
            Action::Motion(v) => c.motion = v,
            Action::Glow(v) => c.glow = v,
            Action::Width(v) => c.width = v,
            Action::Screen(s, id) => {
                c.scope = s;
                c.monitor = id;
            }
            Action::Game(mode) => {
                c.game = mode;
                self.save();
                self.scene.stop();
                if self.state.tracker.online() && !self.state.error {
                    self.scene.show(self.device_name(), false, false);
                }
                return;
            }
            Action::Startup(enabled) => {
                if startup::set(enabled).is_err() {
                    alert("无法更新开机自动启动。请检查当前用户的启动文件夹权限及同名快捷方式。");
                }
                return;
            }
            Action::Software => c.software = !c.software,
            Action::Glass => c.acrylic = !c.acrylic,
            Action::Quit => {
                PostQuitMessage(0);
                return;
            }
        }
        self.save();
        self.scene.reset();
        self.preview();
    }
    unsafe fn icon_data(&self) -> NOTIFYICONDATAW {
        NOTIFYICONDATAW {
            cbSize: std::mem::size_of::<NOTIFYICONDATAW>() as u32,
            hWnd: self.hwnd,
            uID: 1,
            ..Default::default()
        }
    }
    pub(super) unsafe fn remove_icon(&self) {
        let _ = Shell_NotifyIconW(NIM_DELETE, &self.icon_data());
    }
    pub(super) unsafe fn sync_icon(&mut self) {
        let tip = format!("KeyBeacon · {}", self.status());
        let key = format!(
            "{}-{}-{}-{}",
            tip,
            self.config.theme,
            self.config.layer(3),
            self.state.tracker.online()
        );
        if key == self.tip {
            return;
        }
        let tint = if self.state.error {
            0xff9f0a
        } else if self.state.tracker.online() {
            COLORS[self.config.theme].0
        } else {
            0x969BA3
        };
        let mut data = self.icon_data();
        let icon = keyboard_icon(tint, self.state.tracker.online() && !self.state.error,
            self.config.layer(3) || self.state.error);
        data.hIcon = match &icon {
            Ok(h) => *h,
            Err(_) => match app_icon().or_else(|_| LoadIconW(None, IDI_APPLICATION)) {
                Ok(shared) => shared,
                Err(_) => return,
            },
        };
        data.uFlags = NIF_ICON | NIF_TIP | NIF_MESSAGE;
        data.uCallbackMessage = WM_TRAY;
        for (dst, src) in data.szTip[..126].iter_mut().zip(tip.encode_utf16()) {
            *dst = src;
        }
        if Shell_NotifyIconW(NIM_MODIFY, &data).as_bool()
            || Shell_NotifyIconW(NIM_ADD, &data).as_bool()
        {
            self.tip = key;
        } else {
            self.tip.clear();
        }
        if let Ok(owned) = icon {
            let _ = DestroyIcon(owned);
        }
    }
}

unsafe fn keyboard_icon(tint: u32, active: bool, highlight: bool) -> Result<HICON> {
    let mut bmp = Bitmap::new(32, 32)?;
    for (n, p) in bmp.pixels().iter_mut().enumerate() {
        let (x, y) = ((n % 32) as i32, (n / 32) as i32);
        let dot = (x - 26).pow(2) + (y - 6).pow(2);
        let xx = if active && highlight { x + 2 } else { x };
        let outer = (2..30).contains(&xx) && (7..26).contains(&y);
        let outline = !(4..28).contains(&xx) || !(9..24).contains(&y);
        let key = (6..27).contains(&xx) && (11..18).contains(&y)
            && (xx-6)%4 < 2 && (y-11)%4 < 2
            || (10..22).contains(&xx) && (20..22).contains(&y);
        *p = if highlight && (active || tint == 0xff9f0a) && dot <= 22 {
            0xff000000 | tint
        } else if highlight && active && dot < 39 {
            0xa0000000
        } else if outer && (outline || key != active) {
            if active { 0xfff4f6fb } else { 0xb89ea4ad }
        } else if outer && active { 0xd0151820 } else { 0 };
    }
    // CreateIconIndirect requires both bitmaps to be out of any DC.
    bmp.deselect();
    let mask = CreateBitmap(32, 32, 1, 1, None);
    if mask.is_invalid() {
        return Err(windows::core::Error::from_win32());
    }
    let result = CreateIconIndirect(&ICONINFO {
        fIcon: true.into(),
        hbmMask: mask,
        hbmColor: bmp.bitmap,
        ..Default::default()
    });
    let _ = DeleteObject(mask.into());
    result
}

pub unsafe fn popup(h: HWND) {
    let Some(menu) = APP.with(|cell| cell.try_borrow_mut().ok()?.as_mut()?.menu().ok()) else {
        return;
    };
    let mut p = POINT::default();
    let _ = GetCursorPos(&mut p);
    let _ = SetForegroundWindow(h);
    let id = TrackPopupMenu(
        menu.0,
        TPM_RETURNCMD | TPM_RIGHTBUTTON,
        p.x,
        p.y,
        None,
        h,
        None,
    )
    .0;
    if id > 0 {
        let _ = PostMessageW(Some(h), WM_ACTION, WPARAM(id as usize), LPARAM(0));
    }
    let _ = PostMessageW(Some(h), WM_NULL, WPARAM(0), LPARAM(0));
}
