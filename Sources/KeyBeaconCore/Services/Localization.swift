import Foundation

public struct L10n: Sendable {
    public let isChinese: Bool

    public init(language: AppLanguage) {
        switch language {
        case .zhHans:
            self.isChinese = true
        case .en:
            self.isChinese = false
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            self.isChinese = preferred.lowercased().hasPrefix("zh")
        }
    }

    private func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }

    // MARK: - Status
    public var statusActive: String { t("键盘已连接本机", "Keyboard Active") }
    public var statusStandby: String { t("等待键盘切入", "Waiting for Keyboard") }
    public var statusPreview: String { t("预览模式", "Preview Mode") }
    public var statusBadgeActive: String { t("在线", "Active") }
    public var statusBadgeStandby: String { t("待机", "Standby") }
    public var statusBadgePreview: String { t("预览", "Preview") }
    public var autoTrackBadge: String { t("自动追踪", "Auto-Tracked") }
    public var statusTooltipActive: String { t("KeyBeacon — 键盘已连接本机", "KeyBeacon — Keyboard Active") }
    public var statusTooltipStandby: String { t("KeyBeacon — 等待键盘切入", "KeyBeacon — Standby") }
    public var hudTitleConnected: String { t("键盘已切入", "Keyboard Active") }
    public var hudTitleDisconnected: String { t("键盘已切走", "Keyboard Detached") }
    public var autoDetectActiveHint: String { t("智能识别外接键鼠中", "Auto-detecting external input") }
    public var noDeviceWatched: String { t("暂未匹配到监听设备", "No matching device connected") }
    public var previewDeviceName: String { t("无线键盘", "Wireless Keyboard") }
    public var popoverDevicesTitle: String { t("监听设备", "Watched Devices") }
    public var autoTrackedHint: String { t("已自动追踪切换设备", "Auto-tracking switched device") }
    public var pinButton: String { t("固定", "Pin") }
    public var allAutoChip: String { t("自动", "Auto") }

    // MARK: - Styles
    public var styleSectionTitle: String { t("提示样式", "Indicator Style") }
    public var stylePill: String { t("顶部胶囊", "Pill") }
    public var styleBorder: String { t("柔光边框", "Border") }
    public var styleHUD: String { t("居中 HUD", "HUD") }
    public var styleCustom: String { t("自由组合", "Custom") }

    public var stylePillDesc: String { t("毛玻璃胶囊 · 呼吸状态灯", "Frosted capsule · breathing beacon") }
    public var styleBorderDesc: String { t("屏幕四边柔光 · 穿透不挡点击", "Soft ambient edge glow · click-through") }
    public var styleHUDDesc: String { t("切换瞬显大卡片 · 菜单栏高亮", "Spring HUD card · menu bar dot") }

    public var layerPill: String { t("毛玻璃胶囊", "Frosted Pill") }
    public var layerBorder: String { t("屏幕柔光边框", "Edge Glow Border") }
    public var layerHUD: String { t("居中 HUD 卡片", "Center HUD Card") }
    public var layerMenuBar: String { t("菜单栏图标高亮", "Menu Bar Highlight") }

    // MARK: - Theme
    public var themeSectionTitle: String { t("强调色", "Accent Theme") }
    public func themeName(_ theme: AccentTheme) -> String {
        switch theme {
        case .emerald: return t("翠绿", "Emerald")
        case .blue: return t("极光蓝", "Blue")
        case .violet: return t("暮紫", "Violet")
        case .amber: return t("琥珀", "Amber")
        case .rose: return t("玫红", "Rose")
        case .aurora: return t("极光", "Aurora")
        case .custom: return t("自定义", "Custom")
        }
    }

    // MARK: - Popover footer
    public var previewButton: String { t("预览切换", "Preview") }
    public var settingsButton: String { t("设置…", "Settings…") }
    public var quitButton: String { t("退出", "Quit") }
    public var soundOn: String { t("提示音已开启", "Sound on") }
    public var soundMuted: String { t("提示音已静音", "Sound muted") }

    // MARK: - Settings Tabs
    public var settingsWindowTitle: String { t("KeyBeacon 设置", "KeyBeacon Settings") }
    public var tabAppearance: String { t("外观", "Appearance") }
    public var tabDevices: String { t("设备监听", "Devices") }
    public var tabBehavior: String { t("通用", "General") }
    public var tabAbout: String { t("关于", "About") }

    // MARK: - Appearance Settings
    public var machineLabelTitle: String { t("本机显示名称", "Machine Label") }
    public var machineLabelPlaceholder: String { t("例如：MacBook / 工位 Mac", "e.g. MacBook / Desk Mac") }
    public var displayScopeTitle: String { t("显示屏幕", "Display Scope") }
    public var displayPrimary: String { t("主显示器", "Primary Display") }
    public var displayMainOnly: String { displayPrimary }
    public var displayAllScreens: String { t("全部显示器", "All Displays") }
    public var displayActiveScreen: String { t("跟随当前活跃屏", "Active Screen") }
    public var displaySelectedScreens: String { t("指定显示器", "Selected Displays") }
    public var primaryDisplayBadge: String { t("主屏", "Primary") }
    public var popoverDisplayTitle: String { t("显示屏幕", "Displays") }
    public var displayAllShort: String { t("全部", "All") }
    public var displayPrimaryShort: String { t("主屏", "Primary") }
    public var displayActiveShort: String { t("跟随", "Active") }
    public var displaySelectedShort: String { t("指定", "Select") }
    public var restoreAutoButton: String { t("恢复自动", "Reset Auto") }
    public var settingsShortButton: String { t("设置", "Settings") }
    public var customColorTitle: String { t("自定义颜色", "Custom Color") }

    public var pillOptionsTitle: String { t("顶部胶囊选项", "Pill Options") }
    public var pillPositionTitle: String { t("显示位置", "Position") }
    public func pillPositionName(_ pos: PillPosition) -> String {
        switch pos {
        case .topCenter: return t("顶部居中", "Top Center")
        case .topLeft: return t("左上角", "Top Left")
        case .topRight: return t("右上角", "Top Right")
        case .bottomCenter: return t("底部居中", "Bottom Center")
        }
    }
    public var persistentDisplay: String { t("常驻显示（切走自动淡出）", "Stay visible until detached") }
    public var autoHideSecondsTitle: String { t("自动隐藏时间", "Auto-hide after") }
    public var pillShowDeviceNameTitle: String { t("显示键盘/设备名称", "Show device name") }
    public var pillCompactTitle: String { t("紧凑模式", "Compact mode") }

    public var borderOptionsTitle: String { t("柔光边框选项", "Edge Border Options") }
    public var borderThicknessTitle: String { t("边框粗细", "Thickness") }
    public var borderGlowIntensityTitle: String { t("柔光强度", "Glow Intensity") }
    public var borderAnimationTitle: String { t("动画效果", "Animation") }
    public func borderAnimationName(_ anim: BorderAnimationStyle) -> String {
        switch anim {
        case .breathing: return t("柔和呼吸", "Breathing")
        case .staticGlow: return t("静态常亮", "Static Glow")
        case .pulseOnSwitch: return t("切换脉冲", "Pulse on Switch")
        }
    }

    public var hudOptionsTitle: String { t("居中 HUD 选项", "Center HUD Options") }
    public var hudDurationTitle: String { t("停留时间", "Duration") }
    public var hudShowOnDisconnectTitle: String { t("切走时也弹出提示", "Also show on detach") }
    public var previewNowButton: String { t("立即预览效果", "Preview Animation") }

    // MARK: - Device Settings
    public var kvmWizardTitle: String { t("一键识别 USB / 绿联切换器", "Auto-Detect KVM / USB Switch") }
    public var kvmWizardIdleDesc: String {
        t("点击「开始识别」，然后按一次切换器切走再切回，即可自动锁定你的键鼠设备。",
          "Click Start, press your USB switch away and back once, and KeyBeacon will lock onto your keyboard/mouse.")
    }
    public var kvmWizardListeningDesc: String {
        t("正在监听 USB 插拔变化… 请按一次切换器（剩余 %d 秒）",
          "Listening for USB changes… press your switch now (%ds left)")
    }
    public var kvmWizardStart: String { t("开始识别", "Start Detection") }
    public var kvmWizardStop: String { t("停止", "Stop") }
    public var kvmWizardApply: String { t("设为监听设备", "Watch Detected Devices") }
    public var kvmWizardNothingYet: String { t("尚未检测到设备变化，请按一下切换器按钮。", "No USB change detected yet. Press your switch button.") }

    public var autoWatchTitle: String { t("未指定设备时自动监测外接键鼠", "Auto-watch external keyboards & mice") }
    public var autoWatchSubtitle: String {
        t("当下方监听列表为空时，自动识别非苹果内置的键盘、鼠标与 2.4G 接收器。",
          "When watchlist is empty, automatically detects non-built-in keyboards, mice, and wireless receivers.")
    }
    public var inputDevicesHeader: String { t("外接键鼠与接收器", "Input Devices & Receivers") }
    public var otherDevicesHeader: String { t("其他 USB 设备与集线器", "Other USB Devices & Hubs") }
    public var watchlistHeader: String { t("已绑定监听规则", "Pinned Watchlist") }
    public var clearWatchlistButton: String { t("清空列表", "Clear") }
    public var refreshDevicesButton: String { t("刷新", "Refresh") }
    public var statusConnectedTag: String { t("在线", "Connected") }
    public var statusOfflineTag: String { t("离线", "Offline") }

    public func deviceKindName(_ kind: USBDeviceKind) -> String {
        switch kind {
        case .keyboard: return t("键盘", "Keyboard")
        case .mouse: return t("鼠标", "Mouse")
        case .hidReceiver: return t("接收器", "Receiver")
        case .hub: return t("集线器", "Hub")
        case .other: return t("其他", "Other")
        }
    }

    // MARK: - Behavior Settings
    public var launchAtLoginTitle: String { t("开机自动启动", "Launch at Login") }
    public var soundOnConnectTitle: String { t("切入提示音", "Connect Sound") }
    public var soundOnDisconnectTitle: String { t("切走提示音", "Disconnect Sound") }
    public var soundNone: String { t("无", "None") }
    public var languageTitle: String { t("界面语言", "Language") }
    public var languageSystem: String { t("跟随系统", "System Default") }
    public var resetDefaultsButton: String { t("恢复默认设置", "Reset to Defaults") }
    public var zeroPermTitle: String { t("零隐私权限弹窗", "Zero Privacy Prompts") }
    public var zeroPermDesc: String {
        t("KeyBeacon 仅通过 macOS 原生 IOKit 监听 USB 设备连接事件，不读取任何按键内容，也无需输入监控或辅助功能权限。",
          "KeyBeacon only observes USB device attach/detach events via native IOKit. It never reads keystrokes and requires no Input Monitoring or Accessibility permissions.")
    }

    // MARK: - About
    public var aboutSubtitle: String {
        t("为多机硬件 USB / KVM 切换器打造的 macOS 键盘焦点指示器",
          "A native macOS keyboard focus indicator for hardware USB & KVM switches")
    }
    public var versionPrefix: String { t("版本", "Version") }
    public var licenseLabel: String { t("KSC-AI-1.0 · 商用/二开需付费 · No Claude", "KSC-AI-1.0 · Paid Commercial · No Claude") }
}
