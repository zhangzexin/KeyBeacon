import AppKit
import Foundation
import KeyBeaconCore
import ServiceManagement

@MainActor
final class AppController: ObservableObject {
    @Published var settings: AppSettings {
        didSet {
            settingsStore.save(settings)
            handleSettingsChanged(from: oldValue)
        }
    }

    @Published private(set) var connectedUSBDevices: [USBDeviceInfo] = []
    @Published private(set) var matchedDevices: [USBDeviceInfo] = []
    @Published private(set) var dynamicSwitchDevices: [USBDeviceInfo] = []
    @Published private(set) var availableDisplays: [DisplayInfo] = []
    @Published private(set) var isKeyboardActive: Bool = false
    @Published private(set) var isPreviewActive: Bool = false

    private var dynamicSwitchRules: [WatchedDeviceRule] {
        dynamicSwitchDevices.map { WatchedDeviceRule(from: $0) }
    }

    // KVM Auto-Learn wizard state
    @Published private(set) var isLearningKVM: Bool = false
    @Published private(set) var learningSecondsLeft: Int = 0
    @Published private(set) var learnedCandidates: [USBDeviceInfo] = []

    // Launch at Login state
    @Published var launchAtLogin: Bool = false

    var onMenuBarUpdate: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    private let settingsStore = SettingsStore()
    private let usbMonitor = IOKitUSBMonitor()
    private let overlayController = OverlayWindowController()
    private var stateMachine = SwitchStateMachine()

    private var debounceTask: Task<Void, Never>?
    private var previewEndTask: Task<Void, Never>?
    private var learnTimerTask: Task<Void, Never>?
    private var learnBaseline: [USBDeviceInfo] = []
    private var learnEvents: [USBDeviceInfo] = []
    private var screenObserver: NSObjectProtocol?
    private var workspaceObserver: NSObjectProtocol?
    private var activeScreenTask: Task<Void, Never>?

    private var isStarted = false

    var l10n: L10n {
        L10n(language: settings.language)
    }

    var activePalette: ThemePalette {
        ThemePalette.resolve(theme: settings.accentTheme, customHex: settings.customAccentHex)
    }

    var effectiveIsActive: Bool {
        isKeyboardActive || isPreviewActive
    }

    var activePrimaryDeviceName: String? {
        if isPreviewActive && matchedDevices.isEmpty {
            return l10n.previewDeviceName
        }
        return DeviceMatchingEngine.primaryDisplayName(devices: matchedDevices, rules: settings.watchedDevices)
    }

    init() {
        self.settings = settingsStore.load()
        refreshLaunchAtLoginStatus()
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        usbMonitor.onSnapshot = { [weak self] devices in
            self?.handleUSBSnapshot(devices)
        }
        usbMonitor.onDeviceAttached = { [weak self] device in
            self?.handleDynamicSwitchEvent(device, isAttach: true)
            self?.recordLearnEvent(device)
        }
        usbMonitor.onDeviceDetached = { [weak self] device in
            self?.handleDynamicSwitchEvent(device, isAttach: false)
            self?.recordLearnEvent(device)
        }

        availableDisplays = OverlayWindowController.currentDisplays()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.availableDisplays = OverlayWindowController.currentDisplays()
            }
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.overlayController.syncActiveScreenIfNeeded()
            }
        }
        updateActiveScreenMonitor()

        usbMonitor.start()
        onMenuBarUpdate?()
    }

    func stop() {
        debounceTask?.cancel()
        previewEndTask?.cancel()
        learnTimerTask?.cancel()
        activeScreenTask?.cancel()
        activeScreenTask = nil
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
            self.workspaceObserver = nil
        }
        usbMonitor.stop()
        overlayController.hideAll()
    }

    private func updateActiveScreenMonitor() {
        let shouldMonitor = settings.displayScope == .activeScreen && effectiveIsActive
        if shouldMonitor && activeScreenTask == nil {
            activeScreenTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled, let self else { return }
                    self.overlayController.syncActiveScreenIfNeeded()
                }
            }
        } else if !shouldMonitor {
            activeScreenTask?.cancel()
            activeScreenTask = nil
        }
    }

    // MARK: - Style & Settings actions
    func selectPreset(_ style: PrimaryStyle) {
        var updated = settings
        updated.applyPreset(style)
        settings = updated
        triggerPreview()
    }

    func selectTheme(_ theme: AccentTheme) {
        var updated = settings
        updated.accentTheme = theme
        settings = updated
        if !effectiveIsActive {
            triggerPreview()
        }
    }

    func toggleSoundMute() {
        var updated = settings
        if updated.soundOnConnect == .none {
            updated.soundOnConnect = .tink
            settings = updated
            SoundFeedback.play(.tink)
        } else {
            updated.soundOnConnect = .none
            updated.soundOnDisconnect = .none
            settings = updated
        }
    }

    func selectDisplayScope(_ scope: DisplayScope) {
        var updated = settings
        updated.displayScope = scope
        if scope == .selectedScreens && updated.selectedDisplayIDs.isEmpty {
            if let primary = availableDisplays.first(where: { $0.isPrimary }) ?? availableDisplays.first {
                updated.selectedDisplayIDs = [primary.id]
            }
        }
        settings = updated
    }

    func toggleSelectedDisplay(_ displayID: UInt32) {
        var updated = settings
        if updated.displayScope != .selectedScreens {
            updated.displayScope = .selectedScreens
            updated.selectedDisplayIDs = [displayID]
        } else if let idx = updated.selectedDisplayIDs.firstIndex(of: displayID) {
            updated.selectedDisplayIDs.remove(at: idx)
            if updated.selectedDisplayIDs.isEmpty {
                updated.displayScope = .mainOnly
            }
        } else {
            updated.selectedDisplayIDs.append(displayID)
        }
        settings = updated
    }

    func resetDefaults() {
        settings = settingsStore.reset()
        triggerPreview()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Non-bundled or unsigned dev runs may reject registration; keep state honest.
        }
        refreshLaunchAtLoginStatus()
    }

    private func refreshLaunchAtLoginStatus() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    // MARK: - Preview
    func triggerPreview() {
        previewEndTask?.cancel()
        isPreviewActive = true

        let displayName = DeviceMatchingEngine.primaryDisplayName(devices: matchedDevices, rules: settings.watchedDevices)
            ?? l10n.previewDeviceName

        overlayController.update(
            settings: settings,
            isActive: true,
            deviceName: displayName,
            triggerTransient: true,
            wasConnected: false
        )
        onMenuBarUpdate?()

        let previewDuration: Double
        if settings.showCenterHUD {
            previewDuration = max(2.2, settings.hudDuration + 0.5)
        } else if settings.showBorder && !settings.borderPersistent {
            previewDuration = max(2.6, settings.borderAutoHideSeconds + 0.3)
        } else if settings.showPill && !settings.pillPersistent {
            previewDuration = max(2.6, settings.pillAutoHideSeconds + 0.3)
        } else {
            previewDuration = 2.8
        }

        previewEndTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(previewDuration))
            guard !Task.isCancelled, let self else { return }
            self.isPreviewActive = false
            self.overlayController.update(
                settings: self.settings,
                isActive: self.isKeyboardActive,
                deviceName: DeviceMatchingEngine.primaryDisplayName(devices: self.matchedDevices, rules: self.settings.watchedDevices),
                triggerTransient: false,
                wasConnected: self.isKeyboardActive
            )
            self.onMenuBarUpdate?()
        }
    }

    // MARK: - Device Watchlist & KVM Auto-Detect
    func refreshDevices() {
        usbMonitor.refreshSnapshot()
    }

    func toggleRule(for device: USBDeviceInfo) {
        dynamicSwitchDevices = []
        var updated = settings
        if let idx = updated.watchedDevices.firstIndex(where: { $0.matches(device) || $0.id == device.matchKey }) {
            updated.watchedDevices.remove(at: idx)
        } else {
            updated.watchedDevices.append(WatchedDeviceRule(from: device))
        }
        settings = updated
    }

    func removeRule(_ rule: WatchedDeviceRule) {
        var updated = settings
        updated.watchedDevices.removeAll { $0.id == rule.id }
        settings = updated
    }

    func clearWatchlist() {
        dynamicSwitchDevices = []
        var updated = settings
        updated.watchedDevices = []
        settings = updated
    }

    func pinDynamicDevices() {
        guard !dynamicSwitchDevices.isEmpty else { return }
        let rules = dynamicSwitchDevices.map { WatchedDeviceRule(from: $0) }
        dynamicSwitchDevices = []
        var updated = settings
        updated.watchedDevices = rules
        settings = updated
    }

    func isDynamicTracked(_ device: USBDeviceInfo) -> Bool {
        settings.watchedDevices.isEmpty && dynamicSwitchRules.contains { $0.matches(device) }
    }

    func isWatched(_ device: USBDeviceInfo) -> Bool {
        settings.watchedDevices.contains { $0.matches(device) || $0.id == device.matchKey }
    }

    func startLearningKVM() {
        learnTimerTask?.cancel()
        learnBaseline = connectedUSBDevices
        learnEvents = []
        learnedCandidates = []
        isLearningKVM = true
        learningSecondsLeft = 15

        learnTimerTask = Task { @MainActor [weak self] in
            for remaining in stride(from: 14, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                self.learningSecondsLeft = remaining
            }
            guard !Task.isCancelled, let self else { return }
            self.isLearningKVM = false
        }
    }

    func stopLearningKVM() {
        learnTimerTask?.cancel()
        isLearningKVM = false
        learningSecondsLeft = 0
    }

    func applyLearnedDevices() {
        guard !learnedCandidates.isEmpty else { return }
        dynamicSwitchDevices = []
        var updated = settings
        updated.watchedDevices = learnedCandidates.map { WatchedDeviceRule(from: $0) }
        settings = updated
        stopLearningKVM()
        triggerPreview()
    }

    private func handleDynamicSwitchEvent(_ device: USBDeviceInfo, isAttach: Bool) {
        guard stateMachine.hasInitialized,
              settings.watchedDevices.isEmpty,
              settings.autoWatchExternalInput,
              !device.isLikelyBuiltInApple,
              device.kind.isInputPeripheral else {
            return
        }

        let wasEmpty = dynamicSwitchDevices.isEmpty
        if !dynamicSwitchDevices.contains(where: { $0.matchKey == device.matchKey }) {
            dynamicSwitchDevices.append(device)
        }

        if isAttach && wasEmpty {
            let matched = DeviceMatchingEngine.matchedDevices(
                in: connectedUSBDevices,
                rules: settings.watchedDevices,
                autoWatchExternalInput: settings.autoWatchExternalInput,
                dynamicSwitchRules: dynamicSwitchRules
            )
            matchedDevices = matched
            if isKeyboardActive {
                isPreviewActive = false
                previewEndTask?.cancel()
                overlayController.update(
                    settings: settings,
                    isActive: true,
                    deviceName: DeviceMatchingEngine.primaryDisplayName(devices: matched, rules: settings.watchedDevices) ?? device.displayName,
                    triggerTransient: true,
                    wasConnected: false
                )
                SoundFeedback.play(settings.soundOnConnect)
                onMenuBarUpdate?()
            }
        }
    }

    private func recordLearnEvent(_ device: USBDeviceInfo) {
        guard isLearningKVM else { return }
        learnEvents.append(device)
        learnedCandidates = DeviceMatchingEngine.detectChangedDevices(
            baseline: learnBaseline,
            observedEvents: learnEvents
        )
    }

    // MARK: - USB Event Pipeline
    private func handleUSBSnapshot(_ devices: [USBDeviceInfo]) {
        connectedUSBDevices = devices
        let matched = DeviceMatchingEngine.matchedDevices(
            in: devices,
            rules: settings.watchedDevices,
            autoWatchExternalInput: settings.autoWatchExternalInput,
            dynamicSwitchRules: dynamicSwitchRules
        )
        matchedDevices = matched

        if !stateMachine.hasInitialized {
            applyTransition(stateMachine.applySnapshot(matched))
            return
        }

        let targetActive = !matched.isEmpty
        let delayMs = targetActive ? stateMachine.connectDebounceMs : stateMachine.disconnectDebounceMs

        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled, let self else { return }
            let transition = self.stateMachine.applySnapshot(self.matchedDevices)
            self.applyTransition(transition)
        }
    }

    private func applyTransition(_ transition: SwitchTransition) {
        let deviceName = DeviceMatchingEngine.primaryDisplayName(devices: matchedDevices, rules: settings.watchedDevices)

        switch transition {
        case .initialSnapshot(let active, _):
            isKeyboardActive = active
            overlayController.update(
                settings: settings,
                isActive: effectiveIsActive,
                deviceName: activePrimaryDeviceName,
                triggerTransient: false,
                wasConnected: false
            )
            onMenuBarUpdate?()

        case .switchedIn:
            isKeyboardActive = true
            isPreviewActive = false
            previewEndTask?.cancel()
            overlayController.update(
                settings: settings,
                isActive: true,
                deviceName: deviceName,
                triggerTransient: true,
                wasConnected: false
            )
            SoundFeedback.play(settings.soundOnConnect)
            onMenuBarUpdate?()

        case .switchedOut:
            isKeyboardActive = false
            if !isPreviewActive {
                overlayController.update(
                    settings: settings,
                    isActive: false,
                    deviceName: nil,
                    triggerTransient: true,
                    wasConnected: true
                )
            }
            SoundFeedback.play(settings.soundOnDisconnect)
            onMenuBarUpdate?()

        case .devicesUpdated:
            overlayController.update(
                settings: settings,
                isActive: effectiveIsActive,
                deviceName: activePrimaryDeviceName,
                triggerTransient: false,
                wasConnected: true
            )
            onMenuBarUpdate?()

        case .unchanged:
            break
        }
        updateActiveScreenMonitor()
    }

    private func handleSettingsChanged(from oldValue: AppSettings) {
        let rulesChanged = oldValue.watchedDevices != settings.watchedDevices
            || oldValue.autoWatchExternalInput != settings.autoWatchExternalInput

        if rulesChanged {
            let matched = DeviceMatchingEngine.matchedDevices(
                in: connectedUSBDevices,
                rules: settings.watchedDevices,
                autoWatchExternalInput: settings.autoWatchExternalInput,
                dynamicSwitchRules: dynamicSwitchRules
            )
            matchedDevices = matched
            let transition = stateMachine.applySnapshot(matched)
            applyTransition(transition)
        } else {
            let layerChanged = oldValue.showPill != settings.showPill
                || oldValue.showBorder != settings.showBorder
                || oldValue.showCenterHUD != settings.showCenterHUD
                || oldValue.displayScope != settings.displayScope
                || oldValue.selectedDisplayIDs != settings.selectedDisplayIDs
                || oldValue.pillPosition != settings.pillPosition

            if layerChanged {
                overlayController.update(
                    settings: settings,
                    isActive: effectiveIsActive,
                    deviceName: activePrimaryDeviceName,
                    triggerTransient: false,
                    wasConnected: isKeyboardActive
                )
            } else {
                overlayController.refreshAppearance(settings: settings)
            }
            updateActiveScreenMonitor()
            onMenuBarUpdate?()
        }
    }
}
