import Foundation

public struct AppSettings: Codable, Sendable, Equatable {
    public var primaryStyle: PrimaryStyle = .pill

    // Individual visual layers
    public var showPill: Bool = true
    public var showBorder: Bool = false
    public var showCenterHUD: Bool = false
    public var highlightMenuBar: Bool = true

    // Pill options
    public var pillPersistent: Bool = true
    public var pillAutoHideSeconds: Double = 3.0
    public var pillPosition: PillPosition = .topCenter
    public var pillShowDeviceName: Bool = true
    public var pillCompact: Bool = false

    // Border options
    public var borderThickness: Double = 3.0
    public var borderGlowIntensity: Double = 0.70
    public var borderAnimation: BorderAnimationStyle = .breathing
    public var borderPersistent: Bool = true
    public var borderAutoHideSeconds: Double = 2.5

    // Center HUD options
    public var hudDuration: Double = 1.8
    public var hudShowOnDisconnect: Bool = false

    // General presentation
    public var displayScope: DisplayScope = .mainOnly
    public var accentTheme: AccentTheme = .emerald
    public var customAccentHex: String = "#30D158"
    public var machineLabel: String

    // Feedback
    public var soundOnConnect: SwitchSound = .tink
    public var soundOnDisconnect: SwitchSound = .none

    // Device matching
    public var autoWatchExternalInput: Bool = true
    public var watchedDevices: [WatchedDeviceRule] = []

    // Localization
    public var language: AppLanguage = .system

    public init(
        primaryStyle: PrimaryStyle = .pill,
        showPill: Bool = true,
        showBorder: Bool = false,
        showCenterHUD: Bool = false,
        highlightMenuBar: Bool = true,
        pillPersistent: Bool = true,
        pillAutoHideSeconds: Double = 3.0,
        pillPosition: PillPosition = .topCenter,
        pillShowDeviceName: Bool = true,
        pillCompact: Bool = false,
        borderThickness: Double = 3.0,
        borderGlowIntensity: Double = 0.70,
        borderAnimation: BorderAnimationStyle = .breathing,
        borderPersistent: Bool = true,
        borderAutoHideSeconds: Double = 2.5,
        hudDuration: Double = 1.8,
        hudShowOnDisconnect: Bool = false,
        displayScope: DisplayScope = .mainOnly,
        accentTheme: AccentTheme = .emerald,
        customAccentHex: String = "#30D158",
        machineLabel: String = AppSettings.defaultMachineLabel(),
        soundOnConnect: SwitchSound = .tink,
        soundOnDisconnect: SwitchSound = .none,
        autoWatchExternalInput: Bool = true,
        watchedDevices: [WatchedDeviceRule] = [],
        language: AppLanguage = .system
    ) {
        self.primaryStyle = primaryStyle
        self.showPill = showPill
        self.showBorder = showBorder
        self.showCenterHUD = showCenterHUD
        self.highlightMenuBar = highlightMenuBar
        self.pillPersistent = pillPersistent
        self.pillAutoHideSeconds = pillAutoHideSeconds
        self.pillPosition = pillPosition
        self.pillShowDeviceName = pillShowDeviceName
        self.pillCompact = pillCompact
        self.borderThickness = borderThickness
        self.borderGlowIntensity = borderGlowIntensity
        self.borderAnimation = borderAnimation
        self.borderPersistent = borderPersistent
        self.borderAutoHideSeconds = borderAutoHideSeconds
        self.hudDuration = hudDuration
        self.hudShowOnDisconnect = hudShowOnDisconnect
        self.displayScope = displayScope
        self.accentTheme = accentTheme
        self.customAccentHex = customAccentHex
        self.machineLabel = machineLabel
        self.soundOnConnect = soundOnConnect
        self.soundOnDisconnect = soundOnDisconnect
        self.autoWatchExternalInput = autoWatchExternalInput
        self.watchedDevices = watchedDevices
        self.language = language
    }

    public mutating func applyPreset(_ style: PrimaryStyle) {
        primaryStyle = style
        switch style {
        case .pill:
            showPill = true
            showBorder = false
            showCenterHUD = false
            highlightMenuBar = true
        case .border:
            showPill = false
            showBorder = true
            showCenterHUD = false
            highlightMenuBar = true
        case .hud:
            showPill = false
            showBorder = false
            showCenterHUD = true
            highlightMenuBar = true
        case .custom:
            break
        }
    }

    public var resolvedPrimaryHex: String {
        accentTheme == .custom ? customAccentHex : accentTheme.primaryHex
    }

    public var resolvedSecondaryHex: String {
        accentTheme == .custom ? customAccentHex : accentTheme.secondaryHex
    }

    public static func defaultMachineLabel() -> String {
        guard let raw = Host.current().localizedName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return "Mac"
        }
        let cleaned = raw
            .replacingOccurrences(of: ".local", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Mac" : String(cleaned.prefix(24))
    }
}

public final class SettingsStore: @unchecked Sendable {
    public static let defaultKey = "dev.keybeacon.settings.v1"

    private let userDefaults: UserDefaults
    private let key: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(userDefaults: UserDefaults = .standard, key: String = SettingsStore.defaultKey) {
        self.userDefaults = userDefaults
        self.key = key
    }

    public func load() -> AppSettings {
        guard let data = userDefaults.data(forKey: key),
              let decoded = try? decoder.decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return decoded
    }

    public func save(_ settings: AppSettings) {
        guard let data = try? encoder.encode(settings) else { return }
        userDefaults.set(data, forKey: key)
    }

    public func reset() -> AppSettings {
        userDefaults.removeObject(forKey: key)
        return AppSettings()
    }
}
