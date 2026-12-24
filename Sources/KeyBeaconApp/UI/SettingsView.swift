import AppKit
import SwiftUI
import KeyBeaconCore

struct SettingsView: View {
    @ObservedObject var controller: AppController
    @State private var showOtherDevices = false
    @State private var customColor: Color = .green

    private var l10n: L10n { controller.l10n }
    private var palette: ThemePalette { controller.activePalette }

    var body: some View {
        TabView {
            appearanceTab
                .tabItem {
                    Label(l10n.tabAppearance, systemImage: "paintbrush.fill")
                }

            devicesTab
                .tabItem {
                    Label(l10n.tabDevices, systemImage: "keyboard.fill")
                }

            behaviorTab
                .tabItem {
                    Label(l10n.tabBehavior, systemImage: "gearshape.fill")
                }

            aboutTab
                .tabItem {
                    Label(l10n.tabAbout, systemImage: "info.circle.fill")
                }
        }
        .frame(width: 600, height: 500)
        .onAppear {
            if let ns = NSColor.kbFromHex(controller.settings.customAccentHex) {
                customColor = Color(nsColor: ns)
            }
        }
    }

    // MARK: - Appearance Tab
    private var appearanceTab: some View {
        Form {
            Section(l10n.styleSectionTitle) {
                HStack(spacing: 10) {
                    StylePreviewCard(
                        style: .pill,
                        title: l10n.stylePill,
                        isSelected: controller.settings.primaryStyle == .pill,
                        palette: palette
                    ) { controller.selectPreset(.pill) }

                    StylePreviewCard(
                        style: .border,
                        title: l10n.styleBorder,
                        isSelected: controller.settings.primaryStyle == .border,
                        palette: palette
                    ) { controller.selectPreset(.border) }

                    StylePreviewCard(
                        style: .hud,
                        title: l10n.styleHUD,
                        isSelected: controller.settings.primaryStyle == .hud,
                        palette: palette
                    ) { controller.selectPreset(.hud) }
                }
                .padding(.vertical, 4)

                Toggle(l10n.layerPill, isOn: layerBinding(\.showPill))
                Toggle(l10n.layerBorder, isOn: layerBinding(\.showBorder))
                Toggle(l10n.layerHUD, isOn: layerBinding(\.showCenterHUD))
                Toggle(l10n.layerMenuBar, isOn: layerBinding(\.highlightMenuBar))
            }

            Section(l10n.themeSectionTitle) {
                HStack {
                    ForEach(AccentTheme.quickSwatches) { theme in
                        Button {
                            controller.selectTheme(theme)
                        } label: {
                            VStack(spacing: 4) {
                                Circle()
                                    .fill(theme == .aurora
                                          ? AnyShapeStyle(AngularGradient(colors: [Color.kbHex("#30D158"), Color.kbHex("#0A84FF"), Color.kbHex("#BF5AF2"), Color.kbHex("#FF375F"), Color.kbHex("#30D158")], center: .center))
                                          : AnyShapeStyle(Color.kbHex(theme.primaryHex)))
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(controller.settings.accentTheme == theme ? Color.primary : .clear, lineWidth: 2)
                                            .padding(-3)
                                    )
                                Text(l10n.themeName(theme))
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 4)

                ColorPicker(l10n.customColorTitle, selection: Binding(
                    get: { customColor },
                    set: { newColor in
                        customColor = newColor
                        let hex = NSColor(newColor).kbHexString()
                        var s = controller.settings
                        s.accentTheme = .custom
                        s.customAccentHex = hex
                        controller.settings = s
                    }
                ), supportsOpacity: false)

                TextField(l10n.machineLabelTitle, text: settingsBinding(\.machineLabel), prompt: Text(l10n.machineLabelPlaceholder))

                Picker(l10n.displayScopeTitle, selection: Binding(
                    get: { controller.settings.displayScope },
                    set: { controller.selectDisplayScope($0) }
                )) {
                    Text(l10n.displayPrimary).tag(DisplayScope.mainOnly)
                    Text(l10n.displayAllScreens).tag(DisplayScope.allScreens)
                    Text(l10n.displayActiveScreen).tag(DisplayScope.activeScreen)
                    Text(l10n.displaySelectedScreens).tag(DisplayScope.selectedScreens)
                }

                if controller.settings.displayScope == .selectedScreens {
                    ForEach(controller.availableDisplays) { display in
                        let checked = controller.settings.selectedDisplayIDs.contains(display.id)
                        HStack(spacing: 10) {
                            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 14))
                                .foregroundStyle(checked ? palette.primary : .secondary)
                            Image(systemName: "display")
                                .foregroundStyle(checked ? palette.primary : .secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    Text(display.name)
                                        .font(.system(size: 12.5, weight: .medium))
                                    if display.isPrimary {
                                        Text(l10n.primaryDisplayBadge)
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(palette.primary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(palette.primary.opacity(0.12), in: Capsule())
                                    }
                                }
                                Text(display.resolutionText)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            controller.toggleSelectedDisplay(display.id)
                        }
                    }
                }
            }

            if controller.settings.showPill {
                Section(l10n.pillOptionsTitle) {
                    Picker(l10n.pillPositionTitle, selection: settingsBinding(\.pillPosition)) {
                        ForEach(PillPosition.allCases) { pos in
                            Text(l10n.pillPositionName(pos)).tag(pos)
                        }
                    }
                    Toggle(l10n.persistentDisplay, isOn: settingsBinding(\.pillPersistent))
                    if !controller.settings.pillPersistent {
                        HStack {
                            Text(l10n.autoHideSecondsTitle)
                            Slider(value: settingsBinding(\.pillAutoHideSeconds), in: 1.5...8.0, step: 0.5)
                            Text(String(format: "%.1fs", controller.settings.pillAutoHideSeconds))
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                    Toggle(l10n.pillShowDeviceNameTitle, isOn: settingsBinding(\.pillShowDeviceName))
                    Toggle(l10n.pillCompactTitle, isOn: settingsBinding(\.pillCompact))
                }
            }

            if controller.settings.showBorder {
                Section(l10n.borderOptionsTitle) {
                    HStack {
                        Text(l10n.borderThicknessTitle)
                        Slider(value: settingsBinding(\.borderThickness), in: 1.5...8.0, step: 0.5)
                        Text(String(format: "%.1fpt", controller.settings.borderThickness))
                            .monospacedDigit()
                            .frame(width: 48, alignment: .trailing)
                    }
                    HStack {
                        Text(l10n.borderGlowIntensityTitle)
                        Slider(value: settingsBinding(\.borderGlowIntensity), in: 0.0...1.0, step: 0.05)
                        Text("\(Int(round(controller.settings.borderGlowIntensity * 100)))%")
                            .monospacedDigit()
                            .frame(width: 42, alignment: .trailing)
                    }
                    Picker(l10n.borderAnimationTitle, selection: settingsBinding(\.borderAnimation)) {
                        ForEach(BorderAnimationStyle.allCases) { anim in
                            Text(l10n.borderAnimationName(anim)).tag(anim)
                        }
                    }
                    Toggle(l10n.persistentDisplay, isOn: settingsBinding(\.borderPersistent))
                    if !controller.settings.borderPersistent {
                        HStack {
                            Text(l10n.autoHideSecondsTitle)
                            Slider(value: settingsBinding(\.borderAutoHideSeconds), in: 1.0...6.0, step: 0.5)
                            Text(String(format: "%.1fs", controller.settings.borderAutoHideSeconds))
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                }
            }

            if controller.settings.showCenterHUD {
                Section(l10n.hudOptionsTitle) {
                    HStack {
                        Text(l10n.hudDurationTitle)
                        Slider(value: settingsBinding(\.hudDuration), in: 0.8...4.0, step: 0.2)
                        Text(String(format: "%.1fs", controller.settings.hudDuration))
                            .monospacedDigit()
                            .frame(width: 40, alignment: .trailing)
                    }
                    Toggle(l10n.hudShowOnDisconnectTitle, isOn: settingsBinding(\.hudShowOnDisconnect))
                }
            }

            Section {
                HStack {
                    Spacer()
                    Button {
                        controller.triggerPreview()
                    } label: {
                        Label(l10n.previewNowButton, systemImage: "sparkles")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.primary)
                    Spacer()
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Devices Tab
    private var devicesTab: some View {
        let inputDevices = controller.connectedUSBDevices.filter { $0.kind.isInputPeripheral }
        let otherDevices = controller.connectedUSBDevices.filter { !$0.kind.isInputPeripheral }

        return Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(l10n.kvmWizardTitle, systemImage: "wand.and.stars")
                            .font(.system(size: 13.5, weight: .semibold))
                        Spacer()
                        if controller.isLearningKVM {
                            Button(l10n.kvmWizardStop) {
                                controller.stopLearningKVM()
                            }
                            .controlSize(.small)
                        } else {
                            Button(l10n.kvmWizardStart) {
                                controller.startLearningKVM()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(palette.primary)
                            .controlSize(.small)
                        }
                    }

                    Text(controller.isLearningKVM
                         ? String(format: l10n.kvmWizardListeningDesc, controller.learningSecondsLeft)
                         : l10n.kvmWizardIdleDesc)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    if !controller.learnedCandidates.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(controller.learnedCandidates) { dev in
                                HStack(spacing: 8) {
                                    Image(systemName: dev.kind.sfSymbolName)
                                        .foregroundStyle(palette.primary)
                                    Text(dev.displayName)
                                        .font(.system(size: 12, weight: .medium))
                                    if dev.hasValidIDs {
                                        Text(dev.vidPidString)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                            }
                            Button(l10n.kvmWizardApply) {
                                controller.applyLearnedDevices()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(palette.primary)
                            .controlSize(.small)
                            .padding(.top, 2)
                        }
                        .padding(8)
                        .background(palette.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    } else if controller.isLearningKVM {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                            Text(l10n.kvmWizardNothingYet)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            if !controller.settings.watchedDevices.isEmpty {
                Section {
                    ForEach(controller.settings.watchedDevices) { rule in
                        let online = controller.connectedUSBDevices.contains { rule.matches($0) }
                        HStack {
                            Image(systemName: rule.kind.sfSymbolName)
                                .foregroundStyle(online ? palette.primary : .secondary)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(rule.displayName)
                                    .font(.system(size: 12.5, weight: .medium))
                                if rule.hasValidIDs {
                                    Text(rule.vidPidString)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(online ? l10n.statusConnectedTag : l10n.statusOfflineTag)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(online ? palette.primary : .secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background((online ? palette.primary : Color.secondary).opacity(0.12), in: Capsule())
                            Button {
                                controller.removeRule(rule)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    HStack {
                        Text(l10n.watchlistHeader)
                        Spacer()
                        Button(l10n.clearWatchlistButton) {
                            controller.clearWatchlist()
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Toggle(l10n.autoWatchTitle, isOn: settingsBinding(\.autoWatchExternalInput))
                    Text(l10n.autoWatchSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                if inputDevices.isEmpty {
                    Text(l10n.noDeviceWatched)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(inputDevices) { device in
                        deviceRow(device)
                    }
                }
            } header: {
                HStack {
                    Text(l10n.inputDevicesHeader)
                    Spacer()
                    Button(l10n.refreshDevicesButton) {
                        controller.refreshDevices()
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.primary)
                }
            }

            if !otherDevices.isEmpty {
                Section {
                    DisclosureGroup(l10n.otherDevicesHeader, isExpanded: $showOtherDevices) {
                        ForEach(otherDevices) { device in
                            deviceRow(device)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func deviceRow(_ device: USBDeviceInfo) -> some View {
        let watched = controller.isWatched(device)
        return HStack(spacing: 10) {
            Button {
                controller.toggleRule(for: device)
            } label: {
                Image(systemName: watched ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(watched ? palette.primary : .secondary)
            }
            .buttonStyle(.plain)

            Image(systemName: device.kind.sfSymbolName)
                .foregroundStyle(device.kind.isInputPeripheral ? palette.primary : .secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(device.displayName)
                    .font(.system(size: 12.5, weight: .medium))
                HStack(spacing: 6) {
                    Text(l10n.deviceKindName(device.kind))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    if device.hasValidIDs {
                        Text(device.vidPidString)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer()

            Circle()
                .fill(palette.primary.opacity(0.85))
                .frame(width: 6, height: 6)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            controller.toggleRule(for: device)
        }
    }

    // MARK: - Behavior Tab
    private var behaviorTab: some View {
        Form {
            Section {
                Toggle(l10n.launchAtLoginTitle, isOn: Binding(
                    get: { controller.launchAtLogin },
                    set: { controller.setLaunchAtLogin($0) }
                ))

                Picker(l10n.languageTitle, selection: settingsBinding(\.language)) {
                    Text(l10n.languageSystem).tag(AppLanguage.system)
                    Text("简体中文").tag(AppLanguage.zhHans)
                    Text("English").tag(AppLanguage.en)
                }
            }

            Section {
                HStack {
                    Picker(l10n.soundOnConnectTitle, selection: settingsBinding(\.soundOnConnect)) {
                        ForEach(SwitchSound.allCases) { sound in
                            Text(sound == .none ? l10n.soundNone : sound.rawValue).tag(sound)
                        }
                    }
                    Button {
                        SoundFeedback.play(controller.settings.soundOnConnect)
                    } label: {
                        Image(systemName: "play.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.settings.soundOnConnect == .none)
                }

                HStack {
                    Picker(l10n.soundOnDisconnectTitle, selection: settingsBinding(\.soundOnDisconnect)) {
                        ForEach(SwitchSound.allCases) { sound in
                            Text(sound == .none ? l10n.soundNone : sound.rawValue).tag(sound)
                        }
                    }
                    Button {
                        SoundFeedback.play(controller.settings.soundOnDisconnect)
                    } label: {
                        Image(systemName: "play.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.settings.soundOnDisconnect == .none)
                }
            }

            Section(l10n.zeroPermTitle) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(palette.primary)
                    Text(l10n.zeroPermDesc)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section {
                HStack {
                    Spacer()
                    Button(l10n.resetDefaultsButton, role: .destructive) {
                        controller.resetDefaults()
                    }
                    Spacer()
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - About Tab
    private var aboutTab: some View {
        VStack(spacing: 16) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.08, green: 0.11, blue: 0.14), Color(red: 0.04, green: 0.06, blue: 0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 88, height: 88)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(palette.linearGradient, lineWidth: 2)
                    )
                    .shadow(color: palette.primary.opacity(0.35), radius: 18, y: 6)

                Image(systemName: "keyboard.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(palette.linearGradient)
            }

            VStack(spacing: 5) {
                Text("KeyBeacon")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text(l10n.aboutSubtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }

            HStack(spacing: 10) {
                Text("\(l10n.versionPrefix) 1.0.0")
                    .font(.system(size: 11.5, design: .monospaced))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.07), in: Capsule())

                Text(l10n.licenseLabel)
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(palette.primary.opacity(0.12), in: Capsule())
                    .foregroundStyle(palette.primary)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Bindings
    private func settingsBinding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { controller.settings[keyPath: keyPath] },
            set: { newValue in
                var s = controller.settings
                s[keyPath: keyPath] = newValue
                controller.settings = s
            }
        )
    }

    private func layerBinding(_ keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { controller.settings[keyPath: keyPath] },
            set: { newValue in
                var s = controller.settings
                s.primaryStyle = .custom
                s[keyPath: keyPath] = newValue
                controller.settings = s
            }
        )
    }
}
