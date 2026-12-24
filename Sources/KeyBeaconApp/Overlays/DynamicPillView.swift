import SwiftUI
import KeyBeaconCore

struct DynamicPillView: View {
    let machineLabel: String
    let deviceName: String?
    let palette: ThemePalette
    let isCompact: Bool
    let showDeviceName: Bool
    let isVisible: Bool
    let isFromTop: Bool

    @State private var pulse = false

    var body: some View {
        HStack(spacing: isCompact ? 8 : 10) {
            // Dual-layer animated beacon dot
            ZStack {
                Circle()
                    .fill(palette.primary.opacity(0.32))
                    .frame(width: isCompact ? 14 : 18, height: isCompact ? 14 : 18)
                    .scaleEffect(pulse ? 1.25 : 0.72)
                    .opacity(pulse ? 0.0 : 0.85)

                Circle()
                    .fill(palette.linearGradient)
                    .frame(width: isCompact ? 7 : 8, height: isCompact ? 7 : 8)
                    .shadow(color: palette.primary.opacity(0.85), radius: 5)
            }
            .frame(width: isCompact ? 14 : 18, height: isCompact ? 14 : 18)

            Image(systemName: "keyboard.fill")
                .font(.system(size: isCompact ? 12 : 13.5, weight: .semibold))
                .foregroundStyle(palette.linearGradient)

            Text(machineLabel)
                .font(.system(size: isCompact ? 12 : 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary.opacity(0.95))
                .lineLimit(1)

            if !isCompact && showDeviceName, let deviceName, !deviceName.isEmpty {
                Rectangle()
                    .fill(Color.primary.opacity(0.16))
                    .frame(width: 1, height: 12)

                Text(deviceName)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 150, alignment: .leading)
            }
        }
        .padding(.horizontal, isCompact ? 12 : 16)
        .padding(.vertical, isCompact ? 7 : 9)
        .background {
            ZStack {
                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active, cornerRadius: 999)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.08),
                                palette.primary.opacity(0.06),
                                Color.black.opacity(0.08)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .clipShape(Capsule())
        }
        .overlay {
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.38),
                            palette.primary.opacity(0.45),
                            Color.white.opacity(0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        }
        .shadow(color: Color.black.opacity(0.28), radius: 14, x: 0, y: 6)
        .shadow(color: palette.primary.opacity(0.22), radius: 10, x: 0, y: 2)
        .scaleEffect(isVisible ? 1.0 : 0.90)
        .offset(y: isVisible ? 0 : (isFromTop ? -14 : 14))
        .opacity(isVisible ? 1.0 : 0.0)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: isVisible)
        .onAppear {
            withAnimation(.easeOut(duration: 1.9).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
        .padding(24) // Transparent room for shadow inside click-through NSPanel
        .fixedSize()
    }
}
