import AppKit
import SwiftUI
import KeyBeaconCore

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AppController
    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    @State private var showCustomLayers = false

    private var l10n: L10n { controller.l10n }
    private var palette: ThemePalette { controller.activePalette }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            statusHeroCard

            styleSection

            themeSection

            Divider()
                .opacity(0.6)

            footerBar
        }
        .padding(14)
        .frame(width: 332)
        .background(
            VisualEffectView(material: .popover, blendingMode: .behindWindow, state: .active)
                .ignoresSafeArea()
        )
        .onAppear {
            showCustomLayers = (controller.settings.primaryStyle == .custom)
        }
    }

    // MARK: - Status Hero Card
    private var statusHeroCard: some View {
        let active = controller.effectiveIsActive
        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(active ? palette.primary.opacity(0.22) : Color.secondary.opacity(0.14))
                    .frame(width: 38, height: 38)
                Image(systemName: active ? "keyboard.fill" : "keyboard")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(active ? palette.linearGradient : LinearGradient(colors: [.secondary, .secondary], startPoint: .top, endPoint: .bottom))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(active ? palette.primary : Color.secondary.opacity(0.45))
                        .frame(width: 7, height: 7)
                    Text(controller.isPreviewActive ? l10n.statusPreview : (active ? l10n.statusActive : l10n.statusStandby))
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                }

                Text(statusSubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 4)

            Text(controller.settings.machineLabel)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(active ? palette.primary : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    (active ? palette.primary : Color.secondary).opacity(0.12),
                    in: Capsule()
                )
        }
        .padding(11)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(active ? palette.primary.opacity(0.28) : Color.primary.opacity(0.08), lineWidth: 0.8)
        )
    }

    private var statusSubtitle: String {
        if let name = controller.activePrimaryDeviceName {
            return name
        }
        if controller.settings.watchedDevices.isEmpty && controller.settings.autoWatchExternalInput {
            return l10n.autoDetectActiveHint
        }
        return l10n.noDeviceWatched
    }

    // MARK: - Style Picker
    private var styleSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(l10n.styleSectionTitle)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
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
                            .font(.system(size: 11, weight: .medium))
                        Image(systemName: showCustomLayers ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(controller.settings.primaryStyle == .custom ? palette.primary : .secondary)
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
                    showCustomLayers = false
                    controller.selectPreset(.pill)
                }

                StylePreviewCard(
                    style: .border,
                    title: l10n.styleBorder,
                    isSelected: controller.settings.primaryStyle == .border,
                    palette: palette
                ) {
                    showCustomLayers = false
                    controller.selectPreset(.border)
                }

                StylePreviewCard(
                    style: .hud,
                    title: l10n.styleHUD,
                    isSelected: controller.settings.primaryStyle == .hud,
                    palette: palette
                ) {
                    showCustomLayers = false
                    controller.selectPreset(.hud)
                }
            }

            if showCustomLayers {
                VStack(spacing: 6) {
                    layerToggleRow(title: l10n.layerPill, icon: "capsule.fill", isOn: binding(for: \.showPill))
                    layerToggleRow(title: l10n.layerBorder, icon: "rectangle.dashed", isOn: binding(for: \.showBorder))
                    layerToggleRow(title: l10n.layerHUD, icon: "square.fill.on.square.fill", isOn: binding(for: \.showCenterHUD))
                    layerToggleRow(title: l10n.layerMenuBar, icon: "menubar.rectangle", isOn: binding(for: \.highlightMenuBar))
                }
                .padding(10)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func binding(for keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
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
                .font(.system(size: 11.5))
                .foregroundStyle(isOn.wrappedValue ? palette.primary : .secondary)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 12))
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
    }

    // MARK: - Theme Swatches
    private var themeSection: some View {
        HStack {
            Text(l10n.themeSectionTitle)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 8) {
                ForEach(AccentTheme.quickSwatches) { theme in
                    let isSelected = controller.settings.accentTheme == theme
                    Button {
                        controller.selectTheme(theme)
                    } label: {
                        ZStack {
                            Circle()
                                .fill(swatchFill(for: theme))
                                .frame(width: 19, height: 19)
                            if isSelected {
                                Circle()
                                    .strokeBorder(Color.white, lineWidth: 2)
                                    .frame(width: 19, height: 19)
                                Circle()
                                    .strokeBorder(Color.primary.opacity(0.45), lineWidth: 1)
                                    .frame(width: 23, height: 23)
                            }
                        }
                        .frame(width: 23, height: 23)
                    }
                    .buttonStyle(.plain)
                    .help(l10n.themeName(theme))
                }
            }
        }
    }

    private func swatchFill(for theme: AccentTheme) -> AnyShapeStyle {
        if theme == .aurora {
            return AnyShapeStyle(
                AngularGradient(
                    colors: [Color.kbHex("#30D158"), Color.kbHex("#0A84FF"), Color.kbHex("#BF5AF2"), Color.kbHex("#FF375F"), Color.kbHex("#30D158")],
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

    // MARK: - Footer
    private var footerBar: some View {
        HStack(spacing: 6) {
            Button {
                controller.triggerPreview()
            } label: {
                Label(l10n.previewButton, systemImage: "sparkles")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(palette.primary)
            .controlSize(.small)

            Button {
                controller.toggleSoundMute()
            } label: {
                Image(systemName: controller.settings.soundOnConnect == .none ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 11.5))
                    .frame(width: 24, height: 22)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help(controller.settings.soundOnConnect == .none ? l10n.soundMuted : l10n.soundOn)

            Spacer()

            Button(l10n.settingsButton) {
                onOpenSettings()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                onQuit()
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11.5))
                    .frame(width: 24, height: 22)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help(l10n.quitButton)
        }
    }
}

struct StylePreviewCard: View {
    let style: PrimaryStyle
    let title: String
    let isSelected: Bool
    let palette: ThemePalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                miniScreenPreview
                    .frame(height: 52)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isSelected ? palette.primary : Color.primary.opacity(0.12), lineWidth: isSelected ? 1.5 : 0.7)
                    )

                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .padding(5)
            .background(
                (isSelected ? palette.primary.opacity(0.12) : Color.primary.opacity(0.03)),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var miniScreenPreview: some View {
        switch style {
        case .pill:
            VStack {
                HStack(spacing: 3) {
                    Circle().fill(palette.primary).frame(width: 4, height: 4)
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.85)).frame(width: 22, height: 2.5)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3.5)
                .background(Color.white.opacity(0.16), in: Capsule())
                .overlay(Capsule().strokeBorder(palette.primary.opacity(0.7), lineWidth: 0.7))
                .padding(.top, 7)
                Spacer()
            }
        case .border:
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(palette.linearGradient, lineWidth: 2.4)
                    .padding(2)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(palette.primary.opacity(0.08))
                    .padding(5)
            }
        case .hud:
            ZStack {
                VStack {
                    HStack {
                        Spacer()
                        Circle().fill(palette.primary).frame(width: 4.5, height: 4.5)
                    }
                    .padding(.horizontal, 7)
                    .padding(.top, 5)
                    Spacer()
                }
                VStack(spacing: 3) {
                    Image(systemName: "keyboard.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.primary)
                    RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.75)).frame(width: 18, height: 2)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.32), lineWidth: 0.6))
            }
        case .custom:
            EmptyView()
        }
    }
}
