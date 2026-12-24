import SwiftUI
import KeyBeaconCore

struct EdgeGlowBorderView: View {
    let palette: ThemePalette
    let thickness: Double
    let glowIntensity: Double
    let animationStyle: BorderAnimationStyle
    let isVisible: Bool
    let pulseToken: Int
    var cornerRadius: CGFloat = 0

    @State private var switchFlash = false

    private var shouldRunTimeline: Bool {
        isVisible && (palette.isAurora || animationStyle == .breathing)
    }

    private var rotationPeriod: Double {
        palette.isAurora ? 4.2 : 7.0
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !shouldRunTimeline)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            let angle = (elapsed.truncatingRemainder(dividingBy: rotationPeriod) / rotationPeriod) * 360.0
            let breatheFactor: Double = {
                guard animationStyle == .breathing else { return 1.0 }
                let wave = (sin(elapsed * (2.0 * .pi / 2.8)) + 1.0) * 0.5
                return 0.62 + wave * 0.38
            }()
            let baseOpacity: Double = {
                guard isVisible else { return 0 }
                switch animationStyle {
                case .staticGlow:
                    return 0.96
                case .breathing:
                    return breatheFactor
                case .pulseOnSwitch:
                    return switchFlash ? 1.0 : 0.66
                }
            }()

            let frameShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            let prismGradient = AngularGradient(
                colors: palette.borderAngularColors,
                center: .center,
                angle: .degrees(angle)
            )
            let bloomGradient = AngularGradient(
                colors: palette.borderAngularColors,
                center: .center,
                angle: .degrees(palette.isAurora ? angle + 22.0 : angle)
            )

            ZStack {
                if glowIntensity > 0.01 {
                    // 1. Tight diffused prism halo
                    frameShape
                        .stroke(prismGradient, lineWidth: CGFloat(4.0 + thickness * 1.4 + glowIntensity * 8.0))
                        .blur(radius: CGFloat(2.5 + glowIntensity * 4.5))
                        .opacity((palette.isAurora ? 0.80 : 0.60) * glowIntensity)

                    // 2. Crisp neon core glow
                    frameShape
                        .stroke(bloomGradient, lineWidth: CGFloat(max(thickness * 1.8, 4.5)))
                        .blur(radius: 2.0)
                        .opacity(0.90 * glowIntensity)
                }

                // 3. Flush 0pt razor-sharp prismatic rim + inner white specular hairline
                frameShape
                    .strokeBorder(prismGradient, lineWidth: thickness)

                frameShape
                    .strokeBorder(
                        Color.white.opacity((palette.isAurora ? 0.45 : 0.30) * max(0.35, glowIntensity)),
                        lineWidth: max(0.6, thickness * 0.20)
                    )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .ignoresSafeArea()
            .drawingGroup()
            .opacity(baseOpacity)
            .animation(.easeInOut(duration: 0.35), value: isVisible)
        }
        .onChange(of: pulseToken) { _, _ in
            triggerPulse()
        }
        .onChange(of: isVisible) { _, newValue in
            if newValue {
                triggerPulse()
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
