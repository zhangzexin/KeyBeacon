import SwiftUI
import KeyBeaconCore

struct CenterHUDView: View {
    let title: String
    let machineLabel: String
    let deviceName: String?
    let palette: ThemePalette
    let isConnected: Bool
    let isVisible: Bool

    var body: some View {
        let tintPrimary = isConnected ? palette.primary : Color.secondary
        let tintGradient: LinearGradient = isConnected
            ? palette.linearGradient
            : LinearGradient(colors: [Color.secondary, Color.secondary.opacity(0.65)], startPoint: .top, endPoint: .bottom)

        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                tintPrimary.opacity(isConnected ? 0.34 : 0.16),
                                tintPrimary.opacity(0.02)
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: 42
                        )
                    )
                    .frame(width: 82, height: 82)

                Circle()
                    .strokeBorder(tintPrimary.opacity(isConnected ? 0.35 : 0.18), lineWidth: 1)
                    .frame(width: 62, height: 62)

                Image(systemName: isConnected ? "keyboard.fill" : "keyboard")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(tintGradient)
                    .scaleEffect(isVisible ? 1.0 : 0.72)
                    .animation(.spring(response: 0.42, dampingFraction: 0.65), value: isVisible)
            }
            .padding(.top, 2)

            Text(title)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)

            HStack(spacing: 6) {
                Circle()
                    .fill(tintGradient)
                    .frame(width: 6.5, height: 6.5)

                Text(machineLabel)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.95))

                if let deviceName, !deviceName.isEmpty {
                    Text("·")
                        .foregroundStyle(Color.white.opacity(0.45))
                    Text(deviceName)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: 120)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.12), in: Capsule())
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(minWidth: 232)
        .background {
            ZStack {
                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active, cornerRadius: 26)
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.black.opacity(0.58))
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.10),
                                tintPrimary.opacity(isConnected ? 0.08 : 0.0),
                                Color.black.opacity(0.08)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.36),
                            tintPrimary.opacity(isConnected ? 0.35 : 0.14),
                            Color.white.opacity(0.08)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
        }
        .shadow(color: Color.black.opacity(0.32), radius: 24, x: 0, y: 12)
        .scaleEffect(isVisible ? 1.0 : 0.88)
        .opacity(isVisible ? 1.0 : 0.0)
        .animation(.spring(response: 0.36, dampingFraction: 0.78), value: isVisible)
        .padding(32) // Transparent room for shadow inside NSPanel
        .fixedSize()
    }
}
