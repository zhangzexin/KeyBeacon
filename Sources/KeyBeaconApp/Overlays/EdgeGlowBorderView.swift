import SwiftUI
import KeyBeaconCore

struct EdgeGlowBorderView: View {
    let palette: ThemePalette
    let thickness: Double
    let glowIntensity: Double
    let animationStyle: BorderAnimationStyle
    let isVisible: Bool
    let pulseToken: Int

    @State private var breatheDimmed = false
    @State private var switchFlash = false
    @State private var auroraAngle: Double = 0

    private var cornerRadius: CGFloat { 12 }
    private var edgeGlowDepth: CGFloat {
        CGFloat(22 + glowIntensity * 42)
    }

    private var activeOpacity: Double {
        guard isVisible else { return 0 }
        switch animationStyle {
        case .staticGlow:
            return 0.95
        case .breathing:
            return breatheDimmed ? 0.56 : 1.0
        case .pulseOnSwitch:
            return switchFlash ? 1.0 : 0.58
        }
    }

    var body: some View {
        ZStack {
            // Four tapered edge ambient glow bands (GPU-cheap, zero full-screen blur)
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [
                        palette.primary.opacity(0.24 * glowIntensity),
                        palette.secondary.opacity(0.07 * glowIntensity),
                        .clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: edgeGlowDepth)

                Spacer(minLength: 0)

                LinearGradient(
                    colors: [
                        palette.secondary.opacity(0.22 * glowIntensity),
                        palette.primary.opacity(0.06 * glowIntensity),
                        .clear
                    ],
                    startPoint: .bottom,
                    endPoint: .top
                )
                .frame(height: edgeGlowDepth)
            }

            HStack(spacing: 0) {
                LinearGradient(
                    colors: [
                        palette.primary.opacity(0.22 * glowIntensity),
                        palette.secondary.opacity(0.06 * glowIntensity),
                        .clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: edgeGlowDepth)

                Spacer(minLength: 0)

                LinearGradient(
                    colors: [
                        palette.secondary.opacity(0.22 * glowIntensity),
                        palette.primary.opacity(0.06 * glowIntensity),
                        .clear
                    ],
                    startPoint: .trailing,
                    endPoint: .leading
                )
                .frame(width: edgeGlowDepth)
            }

            // Crisp luminous outer border stroke
            if palette.isAurora {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        AngularGradient(
                            colors: palette.auroraAngularColors,
                            center: .center,
                            angle: .degrees(auroraAngle)
                        ),
                        lineWidth: thickness
                    )
                    .padding(thickness * 0.5)
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [palette.primary, palette.secondary, palette.primary.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: thickness
                    )
                    .padding(thickness * 0.5)
            }

            // Inner specular hairline for refined glass-like rim
            RoundedRectangle(cornerRadius: max(4, cornerRadius - thickness), style: .continuous)
                .strokeBorder(Color.white.opacity(0.22 * glowIntensity), lineWidth: 0.75)
                .padding(thickness + 0.5)
        }
        .ignoresSafeArea()
        .opacity(activeOpacity)
        .animation(.easeInOut(duration: 0.35), value: isVisible)
        .onAppear {
            configureAnimations()
        }
        .onChange(of: animationStyle) { _, _ in
            configureAnimations()
        }
        .onChange(of: pulseToken) { _, _ in
            triggerPulse()
        }
        .onChange(of: isVisible) { _, newValue in
            if newValue {
                configureAnimations()
                triggerPulse()
            }
        }
    }

    private func configureAnimations() {
        if palette.isAurora {
            withAnimation(.linear(duration: 10).repeatForever(autoreverses: false)) {
                auroraAngle = 360
            }
        }
        if animationStyle == .breathing {
            breatheDimmed = false
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                breatheDimmed = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.25)) {
                breatheDimmed = false
            }
        }
    }

    private func triggerPulse() {
        guard animationStyle == .pulseOnSwitch else { return }
        switchFlash = true
        withAnimation(.easeOut(duration: 1.35)) {
            switchFlash = false
        }
    }
}
