import AppKit
import SwiftUI
import KeyBeaconCore

final class ClickThroughPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    init(frame: NSRect, level: NSWindow.Level = .statusBar) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        self.level = level
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
    }
}

@MainActor
final class OverlayPresentationState: ObservableObject {
    @Published var isPillVisible = false
    @Published var isBorderVisible = false
    @Published var isHUDVisible = false
    @Published var hudConnected = true
    @Published var pulseToken = 0
}

@MainActor
final class OverlayWindowController {
    private var pillPanels: [CGDirectDisplayID: ClickThroughPanel] = [:]
    private var borderPanels: [CGDirectDisplayID: ClickThroughPanel] = [:]
    private var hudPanels: [CGDirectDisplayID: ClickThroughPanel] = [:]

    private let presentation = OverlayPresentationState()
    private var currentSettings = AppSettings()
    private var currentDeviceName: String?
    private var currentIsActive = false

    private var pillHideTask: Task<Void, Never>?
    private var borderHideTask: Task<Void, Never>?
    private var hudHideTask: Task<Void, Never>?
    private var orderOutPillTask: Task<Void, Never>?
    private var orderOutBorderTask: Task<Void, Never>?
    private var orderOutHUDTask: Task<Void, Never>?

    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.rebuildPanels()
            }
        }
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    func update(settings: AppSettings, isActive: Bool, deviceName: String?, triggerTransient: Bool, wasConnected: Bool) {
        self.currentSettings = settings
        self.currentIsActive = isActive
        self.currentDeviceName = deviceName

        let targetScreens = resolvedScreens(settings: settings)
        pruneStalePanels(validIDs: Set(targetScreens.compactMap { screenID(for: $0) }))

        if isActive {
            // Pill
            if settings.showPill {
                showPill(on: targetScreens, settings: settings, deviceName: deviceName, resetAutoHide: triggerTransient || !presentation.isPillVisible)
            } else {
                hidePill()
            }

            // Border
            if settings.showBorder {
                showBorder(on: targetScreens, settings: settings, triggerPulse: triggerTransient, resetAutoHide: triggerTransient || !presentation.isBorderVisible)
            } else {
                hideBorder()
            }

            // Center HUD
            if settings.showCenterHUD && triggerTransient {
                showHUD(on: targetScreens, settings: settings, deviceName: deviceName, isConnected: true)
            } else if !settings.showCenterHUD {
                hideHUD()
            }
        } else {
            hidePill()
            hideBorder()

            if settings.showCenterHUD && settings.hudShowOnDisconnect && triggerTransient && wasConnected {
                showHUD(on: targetScreens, settings: settings, deviceName: nil, isConnected: false)
            } else if !triggerTransient {
                hideHUD()
            }
        }
    }

    func refreshAppearance(settings: AppSettings) {
        self.currentSettings = settings
        let targetScreens = resolvedScreens(settings: settings)
        pruneStalePanels(validIDs: Set(targetScreens.compactMap { screenID(for: $0) }))

        if presentation.isPillVisible && settings.showPill {
            attachPillContent(on: targetScreens, settings: settings, deviceName: currentDeviceName)
        }
        if presentation.isBorderVisible && settings.showBorder {
            attachBorderContent(on: targetScreens, settings: settings)
        }
        if presentation.isHUDVisible && settings.showCenterHUD {
            attachHUDContent(on: targetScreens, settings: settings, deviceName: currentDeviceName, isConnected: presentation.hudConnected)
        }
    }

    func hideAll() {
        hidePill()
        hideBorder()
        hideHUD()
    }

    private func rebuildPanels() {
        let targetScreens = resolvedScreens(settings: currentSettings)
        pruneStalePanels(validIDs: Set(targetScreens.compactMap { screenID(for: $0) }))
        if presentation.isPillVisible && currentSettings.showPill {
            attachPillContent(on: targetScreens, settings: currentSettings, deviceName: currentDeviceName)
        }
        if presentation.isBorderVisible && currentSettings.showBorder {
            attachBorderContent(on: targetScreens, settings: currentSettings)
        }
        if presentation.isHUDVisible && currentSettings.showCenterHUD {
            attachHUDContent(on: targetScreens, settings: currentSettings, deviceName: currentDeviceName, isConnected: presentation.hudConnected)
        }
    }

    // MARK: - Pill
    private func showPill(on screens: [NSScreen], settings: AppSettings, deviceName: String?, resetAutoHide: Bool) {
        orderOutPillTask?.cancel()
        if resetAutoHide { pillHideTask?.cancel() }

        attachPillContent(on: screens, settings: settings, deviceName: deviceName)
        for screen in screens {
            if let id = screenID(for: screen), let panel = pillPanels[id] {
                panel.alphaValue = 1.0
                panel.orderFrontRegardless()
            }
        }

        presentation.isPillVisible = true

        if !settings.pillPersistent && resetAutoHide {
            let duration = max(1.0, settings.pillAutoHideSeconds)
            pillHideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                self?.hidePill()
            }
        }
    }

    private func hidePill() {
        pillHideTask?.cancel()
        orderOutPillTask?.cancel()
        guard presentation.isPillVisible else { return }
        presentation.isPillVisible = false
        orderOutPillTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self, !self.presentation.isPillVisible else { return }
            self.pillPanels.values.forEach { $0.orderOut(nil) }
        }
    }

    private func attachPillContent(on screens: [NSScreen], settings: AppSettings, deviceName: String?) {
        let palette = ThemePalette.resolve(theme: settings.accentTheme, customHex: settings.customAccentHex)
        let isFromTop = settings.pillPosition != .bottomCenter

        for screen in screens {
            guard let id = screenID(for: screen) else { continue }
            let panel = pillPanels[id] ?? ClickThroughPanel(frame: screen.frame)
            pillPanels[id] = panel

            let root = PillHostContainer(
                state: presentation,
                machineLabel: settings.machineLabel,
                deviceName: deviceName,
                palette: palette,
                isCompact: settings.pillCompact,
                showDeviceName: settings.pillShowDeviceName,
                isFromTop: isFromTop
            )
            let hosting = NSHostingView(rootView: root)
            panel.contentView = hosting
            hosting.layoutSubtreeIfNeeded()
            let size = hosting.fittingSize
            let panelSize = NSSize(width: max(180, size.width), height: max(90, size.height))
            panel.setFrame(pillFrame(on: screen, size: panelSize, position: settings.pillPosition), display: true)
        }
    }

    private func pillFrame(on screen: NSScreen, size: NSSize, position: PillPosition) -> NSRect {
        let visible = screen.visibleFrame
        let shadowPad: CGFloat = 24
        let edgeMargin: CGFloat = 6
        let topClearance: CGFloat = 6

        let x: CGFloat
        let y: CGFloat
        switch position {
        case .topCenter:
            x = visible.midX - size.width * 0.5
            y = visible.maxY - size.height + shadowPad - topClearance
        case .topLeft:
            x = visible.minX - shadowPad + edgeMargin
            y = visible.maxY - size.height + shadowPad - topClearance
        case .topRight:
            x = visible.maxX - size.width + shadowPad - edgeMargin
            y = visible.maxY - size.height + shadowPad - topClearance
        case .bottomCenter:
            x = visible.midX - size.width * 0.5
            y = visible.minY - shadowPad + edgeMargin
        }
        return NSRect(origin: NSPoint(x: x, y: y), size: size)
    }

    // MARK: - Border
    private func showBorder(on screens: [NSScreen], settings: AppSettings, triggerPulse: Bool, resetAutoHide: Bool) {
        orderOutBorderTask?.cancel()
        if resetAutoHide { borderHideTask?.cancel() }

        presentation.isBorderVisible = true
        attachBorderContent(on: screens, settings: settings)
        for screen in screens {
            if let id = screenID(for: screen), let panel = borderPanels[id] {
                panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.22
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().alphaValue = 1.0
                }
            }
        }

        if triggerPulse {
            presentation.pulseToken &+= 1
        }

        if !settings.borderPersistent && resetAutoHide {
            let duration = max(0.8, settings.borderAutoHideSeconds)
            borderHideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                self?.hideBorder()
            }
        }
    }

    private func hideBorder() {
        borderHideTask?.cancel()
        orderOutBorderTask?.cancel()
        guard presentation.isBorderVisible || borderPanels.values.contains(where: { $0.isVisible }) else { return }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            for panel in borderPanels.values where panel.isVisible {
                panel.animator().alphaValue = 0.0
            }
        }

        orderOutBorderTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled, let self else { return }
            self.presentation.isBorderVisible = false
            self.borderPanels.values.forEach { $0.orderOut(nil) }
        }
    }

    private func attachBorderContent(on screens: [NSScreen], settings: AppSettings) {
        let palette = ThemePalette.resolve(theme: settings.accentTheme, customHex: settings.customAccentHex)
        for screen in screens {
            guard let id = screenID(for: screen) else { continue }
            let panel: ClickThroughPanel
            if let existing = borderPanels[id] {
                panel = existing
            } else {
                panel = ClickThroughPanel(frame: screen.frame, level: .screenSaver)
                panel.alphaValue = 0.0
                borderPanels[id] = panel
            }
            panel.setFrame(screen.frame, display: true)

            let screenCornerRadius: CGFloat = screen.safeAreaInsets.top > 0 ? 12 : 0
            let root = BorderHostContainer(
                state: presentation,
                palette: palette,
                thickness: settings.borderThickness,
                glowIntensity: settings.borderGlowIntensity,
                animationStyle: settings.borderAnimation,
                cornerRadius: screenCornerRadius
            )
            if let hosting = panel.contentView as? NSHostingView<BorderHostContainer> {
                hosting.rootView = root
                hosting.frame = NSRect(origin: .zero, size: screen.frame.size)
            } else {
                let hosting = NSHostingView(rootView: root)
                hosting.frame = NSRect(origin: .zero, size: screen.frame.size)
                hosting.autoresizingMask = [.width, .height]
                panel.contentView = hosting
            }
        }
    }

    // MARK: - Center HUD
    private func showHUD(on screens: [NSScreen], settings: AppSettings, deviceName: String?, isConnected: Bool) {
        hudHideTask?.cancel()
        orderOutHUDTask?.cancel()
        presentation.hudConnected = isConnected

        attachHUDContent(on: screens, settings: settings, deviceName: deviceName, isConnected: isConnected)
        for screen in screens {
            if let id = screenID(for: screen), let panel = hudPanels[id] {
                panel.alphaValue = 1.0
                panel.orderFrontRegardless()
            }
        }

        presentation.isHUDVisible = true

        let duration = max(0.8, settings.hudDuration)
        hudHideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.hideHUD()
        }
    }

    private func hideHUD() {
        hudHideTask?.cancel()
        orderOutHUDTask?.cancel()
        guard presentation.isHUDVisible else { return }
        presentation.isHUDVisible = false
        orderOutHUDTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled, let self, !self.presentation.isHUDVisible else { return }
            self.hudPanels.values.forEach { $0.orderOut(nil) }
        }
    }

    private func attachHUDContent(on screens: [NSScreen], settings: AppSettings, deviceName: String?, isConnected: Bool) {
        let palette = ThemePalette.resolve(theme: settings.accentTheme, customHex: settings.customAccentHex)
        let l10n = L10n(language: settings.language)
        let title = isConnected ? l10n.hudTitleConnected : l10n.hudTitleDisconnected

        for screen in screens {
            guard let id = screenID(for: screen) else { continue }
            let panel = hudPanels[id] ?? ClickThroughPanel(frame: screen.frame)
            hudPanels[id] = panel

            let root = HUDHostContainer(
                state: presentation,
                title: title,
                machineLabel: settings.machineLabel,
                deviceName: deviceName,
                palette: palette
            )
            let hosting = NSHostingView(rootView: root)
            panel.contentView = hosting
            hosting.layoutSubtreeIfNeeded()
            let size = hosting.fittingSize
            let panelSize = NSSize(width: max(300, size.width), height: max(220, size.height))
            let frame = NSRect(
                x: screen.visibleFrame.midX - panelSize.width * 0.5,
                y: screen.visibleFrame.midY - panelSize.height * 0.5,
                width: panelSize.width,
                height: panelSize.height
            )
            panel.setFrame(frame, display: true)
        }
    }

    // MARK: - Helpers
    static func currentDisplays() -> [DisplayInfo] {
        NSScreen.screens.enumerated().compactMap { index, screen in
            guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            return DisplayInfo(
                id: num.uint32Value,
                name: screen.localizedName,
                width: Int(round(screen.frame.width)),
                height: Int(round(screen.frame.height)),
                isPrimary: index == 0
            )
        }
    }

    private func resolvedScreens(settings: AppSettings) -> [NSScreen] {
        let allScreens = NSScreen.screens
        guard let primary = allScreens.first else { return [] }

        switch settings.displayScope {
        case .mainOnly:
            return [primary]
        case .allScreens:
            return allScreens
        case .activeScreen:
            let mouse = NSEvent.mouseLocation
            if let mouseScreen = allScreens.first(where: { $0.frame.contains(mouse) }) {
                return [mouseScreen]
            }
            return [NSScreen.main ?? primary]
        case .selectedScreens:
            if settings.selectedDisplayIDs.isEmpty {
                return [primary]
            }
            let selected = Set(settings.selectedDisplayIDs)
            let matched = allScreens.filter { screen in
                guard let id = screenID(for: screen) else { return false }
                return selected.contains(id)
            }
            return matched.isEmpty ? [primary] : matched
        }
    }

    private var lastActiveScreenID: CGDirectDisplayID?

    func syncActiveScreenIfNeeded() {
        guard currentSettings.displayScope == .activeScreen, currentIsActive else { return }
        guard let target = resolvedScreens(settings: currentSettings).first,
              let newID = screenID(for: target) else {
            return
        }
        if lastActiveScreenID != newID {
            lastActiveScreenID = newID
            update(
                settings: currentSettings,
                isActive: true,
                deviceName: currentDeviceName,
                triggerTransient: false,
                wasConnected: true
            )
        }
    }

    private func screenID(for screen: NSScreen) -> CGDirectDisplayID? {
        guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return CGDirectDisplayID(num.uint32Value)
    }

    private func pruneStalePanels(validIDs: Set<CGDirectDisplayID>) {
        for (id, panel) in pillPanels where !validIDs.contains(id) {
            panel.orderOut(nil)
            panel.close()
            pillPanels.removeValue(forKey: id)
        }
        for (id, panel) in borderPanels where !validIDs.contains(id) {
            panel.orderOut(nil)
            panel.close()
            borderPanels.removeValue(forKey: id)
        }
        for (id, panel) in hudPanels where !validIDs.contains(id) {
            panel.orderOut(nil)
            panel.close()
            hudPanels.removeValue(forKey: id)
        }
    }
}

private struct PillHostContainer: View {
    @ObservedObject var state: OverlayPresentationState
    let machineLabel: String
    let deviceName: String?
    let palette: ThemePalette
    let isCompact: Bool
    let showDeviceName: Bool
    let isFromTop: Bool

    var body: some View {
        DynamicPillView(
            machineLabel: machineLabel,
            deviceName: deviceName,
            palette: palette,
            isCompact: isCompact,
            showDeviceName: showDeviceName,
            isVisible: state.isPillVisible,
            isFromTop: isFromTop
        )
    }
}

private struct BorderHostContainer: View {
    @ObservedObject var state: OverlayPresentationState
    let palette: ThemePalette
    let thickness: Double
    let glowIntensity: Double
    let animationStyle: BorderAnimationStyle
    let cornerRadius: CGFloat

    var body: some View {
        EdgeGlowBorderView(
            palette: palette,
            thickness: thickness,
            glowIntensity: glowIntensity,
            animationStyle: animationStyle,
            isVisible: state.isBorderVisible,
            pulseToken: state.pulseToken,
            cornerRadius: cornerRadius
        )
    }
}

private struct HUDHostContainer: View {
    @ObservedObject var state: OverlayPresentationState
    let title: String
    let machineLabel: String
    let deviceName: String?
    let palette: ThemePalette

    var body: some View {
        CenterHUDView(
            title: title,
            machineLabel: machineLabel,
            deviceName: deviceName,
            palette: palette,
            isConnected: state.hudConnected,
            isVisible: state.isHUDVisible
        )
    }
}
