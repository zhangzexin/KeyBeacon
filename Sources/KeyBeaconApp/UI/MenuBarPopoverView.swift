import AppKit
import SwiftUI
import KeyBeaconCore

private struct PanelHeightPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AppController
    let onOpenSettings: () -> Void
    let onQuit: () -> Void
    var onHeightChange: ((CGFloat) -> Void)? = nil

    @State private var showCustomLayers = false

    private var l10n: L10n { controller.l10n }
    private var palette: ThemePalette { controller.activePalette }

    private let twoColumnGrid = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            statusHeaderCard

            appearanceModuleCard

            if !popoverChipDevices.isEmpty {
                devicesModuleCard
            }

            if controller.availableDisplays.count > 1 {
                displaysModuleCard
            }

            footerActionBar
                .padding(.top, 2)
        }
        .padding(12)
        .frame(width: 320)
        .background {
            GeometryReader { geo in
                Color.clear
                    .preference(key: PanelHeightPreferenceKey.self, value: geo.size.height)
            }
        }
        .background {
            VisualEffectView(material: .popover, blendingMode: .behindWindow, state: .active, cornerRadius: 18)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.24),
                            Color.white.opacity(0.08),
                            Color.white.opacity(0.06)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        }
        .onPreferenceChange(PanelHeightPreferenceKey.self) { height in
            onHeightChange?(height)
        }
        .onAppear {
            showCustomLayers = (controller.settings.primaryStyle == .custom)
        }
    }

    // MARK: - Card 1: Status Header
    private var statusHeaderCard: some View {
        let active = controller.effectiveIsActive
        let statusBadgeText: String = controller.isPreviewActive
            ? l10n.statusBadgePreview
            : (active ? l10n.statusBadgeActive : l10n.statusBadgeStandby)

        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(active ? palette.primary.opacity(0.20) : Color.secondary.opacity(0.14))
                    .frame(width: 34, height: 34)
                Image(systemName: active ? "keyboard.fill" : "keyboard")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(
                        active
                            ? palette.linearGradient
                            : LinearGradient(colors: [.secondary, .secondary], startPoint: .top, endPoint: .bottom)
                    )
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(controller.isPreviewActive ? l10n.statusPreview : (active ? l10n.statusActive : l10n.statusStandby))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)

                Text(statusSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                Circle()
                    .fill(active ? Color.white.opacity(0.95) : Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
                Text(statusBadgeText)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(active ? Color.white.opacity(0.96) : .secondary)
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(
                active ? palette.primary.opacity(0.84) : Color.secondary.opacity(0.14),
                in: Capsule()
            )
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(10)
        .modifier(ModuleCardModifier(borderColor: active ? palette.primary.opacity(0.24) : Color.primary.opacity(0.08)))
    }

    private var statusSubtitle: String {
        let machine = controller.settings.machineLabel
        if let name = controller.activePrimaryDeviceName {
            return "\(name) · \(machine)"
        }
        if controller.settings.watchedDevices.isEmpty && controller.settings.autoWatchExternalInput {
            return "\(l10n.autoDetectActiveHint) · \(machine)"
        }
        return "\(l10n.noDeviceWatched) · \(machine)"
    }

    // MARK: - Card 2: Appearance Module (Style + Theme)
    private var appearanceModuleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(l10n.styleSectionTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                        showCustomLayers.toggle()
                        if showCustomLayers && controller.settings.primaryStyle != .custom {
                            var s = controller.settings
                            s.primaryStyle = .custom
                            controller.settings = s
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(l10n.styleCustom)
                            .font(.system(size: 10.5, weight: .medium))
                        Image(systemName: showCustomLayers ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .foregroundStyle(controller.settings.primaryStyle == .custom ? palette.primary : .secondary)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(
                        controller.settings.primaryStyle == .custom
                            ? palette.primary.opacity(0.14)
                            : Color.primary.opacity(0.06),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                StylePreviewCard(
                    style: .pill,
                    title: l10n.stylePill,
                    isSelected: controller.settings.primaryStyle == .pill,
                    palette: palette
                ) {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        showCustomLayers = false
                    }
                    controller.selectPreset(.pill)
                }

                StylePreviewCard(
                    style: .border,
                    title: l10n.styleBorder,
                    isSelected: controller.settings.primaryStyle == .border,
                    palette: palette
                ) {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        showCustomLayers = false
                    }
                    controller.selectPreset(.border)
                }

                StylePreviewCard(
                    style: .hud,
                    title: l10n.styleHUD,
                    isSelected: controller.settings.primaryStyle == .hud,
                    palette: palette
                ) {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        showCustomLayers = false
                    }
                    controller.selectPreset(.hud)
                }
            }

            if showCustomLayers {
                VStack(spacing: 2) {
                    layerToggleRow(title: l10n.layerPill, icon: "capsule.fill", isOn: layerBinding(for: \.showPill))
                    layerToggleRow(title: l10n.layerBorder, icon: "rectangle.dashed", isOn: layerBinding(for: \.showBorder))
                    layerToggleRow(title: l10n.layerHUD, icon: "square.fill.on.square.fill", isOn: layerBinding(for: \.showCenterHUD))
                    layerToggleRow(title: l10n.layerMenuBar, icon: "menubar.rectangle", isOn: layerBinding(for: \.highlightMenuBar))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 0.75)

            HStack {
                Text(l10n.themeSectionTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 10) {
                    ForEach(AccentTheme.quickSwatches) { theme in
                        let isSelected = controller.settings.accentTheme == theme
                        Button {
                            controller.selectTheme(theme)
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(swatchFill(for: theme))
                                    .frame(width: 18, height: 18)
                                if isSelected {
                                    Circle()
                                        .strokeBorder(Color.white, lineWidth: 2)
                                        .frame(width: 18, height: 18)
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(0.42), lineWidth: 0.8)
                                        .frame(width: 22, height: 22)
                                }
                            }
                            .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .help(l10n.themeName(theme))
                    }
                }
            }
        }
        .padding(10)
        .modifier(ModuleCardModifier())
    }

    // MARK: - Card 3: Devices Module
    private var devicesModuleCard: some View {
        let chipDevices = popoverChipDevices
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(l10n.popoverDevicesTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if controller.settings.watchedDevices.isEmpty && !controller.dynamicSwitchDevices.isEmpty {
                    HStack(spacing: 6) {
                        Text(l10n.autoTrackBadge)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.primary)
                        Button(l10n.pinButton) {
                            controller.pinDynamicDevices()
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(palette.primary, in: Capsule())
                    }
                } else if !controller.settings.watchedDevices.isEmpty {
                    Button(l10n.restoreAutoButton) {
                        controller.clearWatchlist()
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }

            LazyVGrid(columns: twoColumnGrid, spacing: 6) {
                ForEach(chipDevices, id: \.matchKey) { device in
                    let pinned = controller.isWatched(device)
                    let autoTracked = controller.isDynamicTracked(device)
                    let online = controller.connectedUSBDevices.contains { $0.matchKey == device.matchKey }
                    let highlighted = pinned || autoTracked

                    Button {
                        controller.toggleRule(for: device)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: pinned ? "checkmark.circle.fill" : device.kind.sfSymbolName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(highlighted ? palette.primary : .secondary)
                                .frame(width: 13)
                            Text(device.displayName)
                                .font(.system(size: 11.5, weight: highlighted ? .semibold : .medium, design: .rounded))
                                .foregroundStyle(highlighted ? .primary : .secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 0)
                            if !online {
                                Circle()
                                    .fill(Color.secondary.opacity(0.45))
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .padding(.horizontal, 9)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(
                            highlighted ? palette.primary.opacity(0.14) : Color.primary.opacity(0.055),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    highlighted ? palette.primary.opacity(0.50) : Color.primary.opacity(0.08),
                                    lineWidth: highlighted ? 1.0 : 0.6
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .modifier(ModuleCardModifier())
    }

    // MARK: - Card 4: Displays Module
    private var displaysModuleCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l10n.popoverDisplayTitle)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            // Unified 4-segment Control Center segmented bar
            HStack(spacing: 2) {
                displaySegmentButton(.allScreens, title: l10n.displayAllShort)
                displaySegmentButton(.mainOnly, title: l10n.displayPrimaryShort)
                displaySegmentButton(.activeScreen, title: l10n.displayActiveShort)
                displaySegmentButton(.selectedScreens, title: l10n.displaySelectedShort)
            }
            .padding(2)
            .frame(height: 26)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            if controller.settings.displayScope == .selectedScreens {
                LazyVGrid(columns: twoColumnGrid, spacing: 6) {
                    ForEach(controller.availableDisplays) { display in
                        let checked = controller.settings.selectedDisplayIDs.contains(display.id)
                        Button {
                            controller.toggleSelectedDisplay(display.id)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: checked ? "checkmark.circle.fill" : "display")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(checked ? palette.primary : .secondary)
                                    .frame(width: 13)
                                Text(display.name)
                                    .font(.system(size: 11, weight: checked ? .semibold : .medium, design: .rounded))
                                    .foregroundStyle(checked ? .primary : .secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 2)
                                if display.isPrimary {
                                    Text(l10n.primaryDisplayBadge)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(checked ? palette.primary : .secondary)
                                        .layoutPriority(1)
                                        .fixedSize()
                                }
                            }
                            .padding(.horizontal, 9)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                checked ? palette.primary.opacity(0.14) : Color.primary.opacity(0.055),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        checked ? palette.primary.opacity(0.50) : Color.primary.opacity(0.08),
                                        lineWidth: checked ? 1.0 : 0.6
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(10)
        .modifier(ModuleCardModifier())
    }

    private func displaySegmentButton(_ scope: DisplayScope, title: String) -> some View {
        let active = controller.settings.displayScope == scope
        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                controller.selectDisplayScope(scope)
            }
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .semibold : .medium, design: .rounded))
                .foregroundStyle(active ? Color.white : .primary.opacity(0.85))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    active ? palette.primary : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Footer Action Bar (Uniform 30pt height across ALL buttons)
    private var footerActionBar: some View {
        HStack(spacing: 6) {
            Button {
                controller.triggerPreview()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(l10n.previewButton)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 30)
            }
            .buttonStyle(ControlActionButtonStyle(tint: palette.primary, isProminent: true))
            .help(l10n.previewButton)

            Button {
                controller.toggleSoundMute()
            } label: {
                Image(systemName: controller.settings.soundOnConnect == .none ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(ControlActionButtonStyle())
            .help(controller.settings.soundOnConnect == .none ? l10n.soundMuted : l10n.soundOn)

            Button {
                onOpenSettings()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 11.5, weight: .medium))
                    Text(l10n.settingsShortButton)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
            }
            .buttonStyle(ControlActionButtonStyle())
            .help(l10n.settingsShortButton)

            Button {
                onQuit()
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(ControlActionButtonStyle())
            .help(l10n.quitButton)
        }
    }

    // MARK: - Helpers
    private func layerBinding(for keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { controller.settings[keyPath: keyPath] },
            set: { newValue in
                var s = controller.settings
                s.primaryStyle = .custom
                s[keyPath: keyPath] = newValue
                controller.settings = s
                controller.triggerPreview()
            }
        )
    }

    private func layerToggleRow(title: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(isOn.wrappedValue ? palette.primary : .secondary)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 11.5))
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .frame(height: 26)
    }

    private func swatchFill(for theme: AccentTheme) -> AnyShapeStyle {
        if theme == .aurora {
            return AnyShapeStyle(
                AngularGradient(
                    colors: [
                        Color.kbHex("#00F5FF"),
                        Color.kbHex("#2E7DFF"),
                        Color.kbHex("#9D4EDD"),
                        Color.kbHex("#FF2E93"),
                        Color.kbHex("#FFCC00"),
                        Color.kbHex("#00F58A"),
                        Color.kbHex("#00F5FF")
                    ],
                    center: .center
                )
            )
        }
        return AnyShapeStyle(
            LinearGradient(
                colors: [Color.kbHex(theme.primaryHex), Color.kbHex(theme.secondaryHex)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var popoverChipDevices: [USBDeviceInfo] {
        var result: [USBDeviceInfo] = []
        var seen = Set<String>()

        for device in controller.connectedUSBDevices where !device.isLikelyBuiltInApple && device.kind.isInputPeripheral {
            if seen.insert(device.matchKey).inserted {
                result.append(device)
            }
        }
        for rule in controller.settings.watchedDevices {
            if result.contains(where: { rule.matches($0) }) {
                continue
            }
            let synthetic = USBDeviceInfo(
                registryEntryID: 0,
                vendorID: rule.vendorID,
                productID: rule.productID,
                productName: rule.productName,
                kind: rule.kind
            )
            if seen.insert(rule.id).inserted {
                result.append(synthetic)
            }
        }
        for device in controller.dynamicSwitchDevices {
            if result.contains(where: {
                $0.matchKey == device.matchKey || $0.displayName.caseInsensitiveCompare(device.displayName) == .orderedSame
            }) {
                continue
            }
            if seen.insert(device.matchKey).inserted {
                result.append(device)
            }
        }
        return DeviceMatchingEngine.sortDevices(result)
    }
}

private struct ModuleCardModifier: ViewModifier {
    var borderColor: Color = Color.primary.opacity(0.08)

    func body(content: Content) -> some View {
        content
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 0.7)
            )
    }
}

private struct ControlActionButtonStyle: ButtonStyle {
    var tint: Color = .primary
    var isProminent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        ControlActionButtonBody(configuration: configuration, tint: tint, isProminent: isProminent)
    }
}

private struct ControlActionButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let tint: Color
    let isProminent: Bool
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .foregroundStyle(isProminent ? Color.white : Color.primary.opacity(0.92))
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isProminent
                            ? tint.opacity(configuration.isPressed ? 0.78 : (isHovered ? 0.94 : 0.88))
                            : Color.primary.opacity(configuration.isPressed ? 0.16 : (isHovered ? 0.12 : 0.08))
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isProminent ? Color.white.opacity(0.22) : Color.primary.opacity(0.09),
                        lineWidth: 0.65
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onHover { isHovered = $0 }
    }
}

struct StylePreviewCard: View {
    let style: PrimaryStyle
    let title: String
    let isSelected: Bool
    let palette: ThemePalette
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                miniScreenPreview
                    .frame(height: 44)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                isSelected ? palette.primary : Color.primary.opacity(0.10),
                                lineWidth: isSelected ? 1.4 : 0.6
                            )
                    )

                Text(title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .padding(5)
            .frame(maxWidth: .infinity)
            .frame(height: 70)
            .background(
                isSelected
                    ? palette.primary.opacity(0.14)
                    : Color.primary.opacity(isHovered ? 0.07 : 0.03),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? palette.primary.opacity(0.45) : Color.clear,
                        lineWidth: 0.8
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    @ViewBuilder
    private var miniScreenPreview: some View {
        switch style {
        case .pill:
            VStack {
                HStack(spacing: 3) {
                    Circle().fill(palette.primary).frame(width: 4, height: 4)
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.88)).frame(width: 22, height: 2.5)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3.5)
                .background(Color.black.opacity(0.55), in: Capsule())
                .overlay(Capsule().strokeBorder(palette.primary.opacity(0.75), lineWidth: 0.7))
                .padding(.top, 6)
                Spacer()
            }
        case .border:
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        palette.isAurora
                            ? AnyShapeStyle(AngularGradient(colors: palette.auroraAngularColors, center: .center))
                            : AnyShapeStyle(palette.linearGradient),
                        lineWidth: 2.2
                    )
                    .padding(1.5)
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(palette.primary.opacity(0.08))
                    .padding(4)
            }
        case .hud:
            ZStack {
                VStack {
                    HStack {
                        Spacer()
                        Circle().fill(palette.primary).frame(width: 4, height: 4)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4.5)
                    Spacer()
                }
                VStack(spacing: 2.5) {
                    Image(systemName: "keyboard.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.primary)
                    RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.8)).frame(width: 16, height: 2)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6))
            }
        case .custom:
            EmptyView()
        }
    }
}
