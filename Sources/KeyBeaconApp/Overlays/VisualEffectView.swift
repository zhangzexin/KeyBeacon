import AppKit
import SwiftUI
import KeyBeaconCore

struct ThemePalette: Sendable {
    let primary: Color
    let secondary: Color
    let primaryNS: NSColor
    let isAurora: Bool

    static func resolve(theme: AccentTheme, customHex: String) -> ThemePalette {
        if theme == .custom {
            let ns = NSColor.kbFromHex(customHex) ?? NSColor(red: 0.19, green: 0.82, blue: 0.35, alpha: 1.0)
            let c = Color(nsColor: ns)
            return ThemePalette(primary: c, secondary: c.opacity(0.75), primaryNS: ns, isAurora: false)
        }
        let nsPrimary = NSColor.kbFromHex(theme.primaryHex) ?? .systemGreen
        let nsSecondary = NSColor.kbFromHex(theme.secondaryHex) ?? .systemTeal
        return ThemePalette(
            primary: Color(nsColor: nsPrimary),
            secondary: Color(nsColor: nsSecondary),
            primaryNS: nsPrimary,
            isAurora: theme == .aurora
        )
    }

    var linearGradient: LinearGradient {
        if isAurora {
            return LinearGradient(
                colors: [
                    Color(nsColor: .kbFromHex("#30D158")!),
                    Color(nsColor: .kbFromHex("#00C7BE")!),
                    Color(nsColor: .kbFromHex("#0A84FF")!),
                    Color(nsColor: .kbFromHex("#BF5AF2")!)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [primary, secondary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var auroraAngularColors: [Color] {
        [
            Color(nsColor: .kbFromHex("#00F5FF")!), // Electric Cyan
            Color(nsColor: .kbFromHex("#2E7DFF")!), // Vivid Azure
            Color(nsColor: .kbFromHex("#9D4EDD")!), // Neon Violet
            Color(nsColor: .kbFromHex("#FF2E93")!), // Hot Magenta
            Color(nsColor: .kbFromHex("#FF5E3A")!), // Vibrant Coral
            Color(nsColor: .kbFromHex("#FFCC00")!), // Solar Gold
            Color(nsColor: .kbFromHex("#00F58A")!), // Electric Mint
            Color(nsColor: .kbFromHex("#00F5FF")!)  // Loop back seamlessly
        ]
    }

    var borderAngularColors: [Color] {
        if isAurora {
            return auroraAngularColors
        }
        return [
            Color.white.opacity(0.85),
            primary,
            secondary,
            primary,
            Color.white.opacity(0.85)
        ]
    }
}

extension Color {
    static func kbHex(_ hex: String) -> Color {
        Color(nsColor: NSColor.kbFromHex(hex) ?? .systemGreen)
    }
}

extension NSColor {
    static func kbFromHex(_ hex: String) -> NSColor? {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    func kbHexString() -> String {
        guard let converted = usingColorSpace(.sRGB) else { return "#30D158" }
        let r = Int(round(converted.redComponent * 255))
        let g = Int(round(converted.greenComponent * 255))
        let b = Int(round(converted.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active
    var cornerRadius: CGFloat = 0

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = true
        if cornerRadius > 0 {
            view.wantsLayer = true
            view.layer?.cornerRadius = cornerRadius
            view.layer?.masksToBounds = true
        }
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
        if cornerRadius > 0 {
            nsView.wantsLayer = true
            nsView.layer?.cornerRadius = cornerRadius
            nsView.layer?.masksToBounds = true
        } else {
            nsView.layer?.cornerRadius = 0
        }
    }
}
