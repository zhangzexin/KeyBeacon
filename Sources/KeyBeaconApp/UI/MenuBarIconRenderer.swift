import AppKit
import KeyBeaconCore

@MainActor
enum MenuBarIconRenderer {
    static func makeStatusImage(isActive: Bool, highlightEnabled: Bool, accentColor: NSColor) -> NSImage {
        let size = NSSize(width: 24, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let symbolName = isActive ? "keyboard.fill" : "keyboard"
            let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: isActive ? .semibold : .regular)
            if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: "KeyBeacon")?.withSymbolConfiguration(config) {
                let symSize = symbol.size
                let drawRect = NSRect(
                    x: (rect.width - symSize.width) * 0.5 - (isActive && highlightEnabled ? 2.0 : 0.0),
                    y: (rect.height - symSize.height) * 0.5,
                    width: symSize.width,
                    height: symSize.height
                )

                if isActive && highlightEnabled {
                    let tinted = tint(symbol, color: NSColor.labelColor)
                    tinted.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
                } else {
                    symbol.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: isActive ? 1.0 : 0.5)
                }
            }

            if isActive && highlightEnabled {
                let dotSize: CGFloat = 6.2
                let dotRect = NSRect(
                    x: rect.maxX - dotSize - 0.8,
                    y: rect.maxY - dotSize - 1.2,
                    width: dotSize,
                    height: dotSize
                )

                // Crisp halo outline for contrast on both light/dark menu bars
                let haloRect = dotRect.insetBy(dx: -1.1, dy: -1.1)
                NSColor.windowBackgroundColor.withAlphaComponent(0.35).setFill()
                NSBezierPath(ovalIn: haloRect).fill()

                accentColor.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            }
            return true
        }
        image.isTemplate = !(isActive && highlightEnabled)
        return image
    }

    private static func tint(_ image: NSImage, color: NSColor) -> NSImage {
        let copy = NSImage(size: image.size)
        copy.lockFocus()
        color.set()
        NSRect(origin: .zero, size: image.size).fill()
        image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero, operation: .destinationIn, fraction: 1.0)
        copy.unlockFocus()
        copy.isTemplate = false
        return copy
    }
}
