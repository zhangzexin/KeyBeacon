import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
let tempDir = FileManager.default.temporaryDirectory
    .appendingPathComponent("KeyBeaconIcon-\(UUID().uuidString)")
let iconsetDir = tempDir.appendingPathComponent("AppIcon.iconset")

try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempDir) }

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)

    // macOS icon safe inset (squircle sits nicely with margin)
    let inset = s * 0.085
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = cardRect.width * 0.225
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: radius, yRadius: radius)

    // Drop shadow behind icon body
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -s * 0.025), blur: s * 0.06, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor.black.setFill()
    cardPath.fill()
    cg.restoreGState()

    // Background obsidian gradient
    cg.saveGState()
    cardPath.addClip()
    let bgColors = [
        NSColor(srgbRed: 0.09, green: 0.13, blue: 0.17, alpha: 1.0).cgColor,
        NSColor(srgbRed: 0.04, green: 0.06, blue: 0.09, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 1]) {
        cg.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: cardRect.maxY), end: CGPoint(x: cardRect.maxX, y: cardRect.minY), options: [])
    }

    // Subtle radial emerald/cyan glow from center
    let glowCenter = CGPoint(x: cardRect.midX, y: cardRect.midY + cardRect.height * 0.04)
    let glowColors = [
        NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 0.38).cgColor,
        NSColor(srgbRed: 0.0, green: 0.78, blue: 0.75, alpha: 0.12).cgColor,
        NSColor.clear.cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0, 0.5, 1]) {
        cg.drawRadialGradient(glow, startCenter: glowCenter, startRadius: 0, endCenter: glowCenter, endRadius: cardRect.width * 0.58, options: [])
    }
    cg.restoreGState()

    // Luminous rim border
    cg.saveGState()
    let rimPath = NSBezierPath(roundedRect: cardRect.insetBy(dx: s * 0.012, dy: s * 0.012), xRadius: radius * 0.96, yRadius: radius * 0.96)
    rimPath.lineWidth = max(1.0, s * 0.022)
    NSColor.clear.setStroke()
    cg.addPath(rimPath.cgPath)
    cg.replacePathWithStrokedPath()
    cg.clip()
    let rimColors = [
        NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 0.95).cgColor,
        NSColor(srgbRed: 0.0, green: 0.78, blue: 0.75, alpha: 0.95).cgColor,
        NSColor(srgbRed: 0.04, green: 0.52, blue: 1.0, alpha: 0.75).cgColor
    ] as CFArray
    if let rimGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: rimColors, locations: [0, 0.55, 1]) {
        cg.drawLinearGradient(rimGrad, start: CGPoint(x: cardRect.minX, y: cardRect.maxY), end: CGPoint(x: cardRect.maxX, y: cardRect.minY), options: [])
    }
    cg.restoreGState()

    // Crisp keyboard SF Symbol centered
    let symbolSize = s * 0.38
    let cfg = NSImage.SymbolConfiguration(pointSize: symbolSize, weight: .semibold)
    if let symbol = NSImage(systemSymbolName: "keyboard.fill", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        let symRect = CGRect(
            x: (s - symbol.size.width) * 0.5,
            y: (s - symbol.size.height) * 0.5 - s * 0.04,
            width: symbol.size.width,
            height: symbol.size.height
        )
        let tinted = NSImage(size: symbol.size)
        tinted.lockFocus()
        let tintRect = NSRect(origin: .zero, size: symbol.size)
        let grad = NSGradient(colors: [
            NSColor(srgbRed: 0.92, green: 1.0, blue: 0.95, alpha: 1.0),
            NSColor(srgbRed: 0.35, green: 0.90, blue: 0.65, alpha: 1.0)
        ])!
        grad.draw(in: tintRect, angle: -90)
        symbol.draw(in: tintRect, from: .zero, operation: .destinationIn, fraction: 1.0)
        tinted.unlockFocus()
        tinted.draw(in: symRect)
    }

    // Glowing beacon dot above keyboard
    let dotDiameter = s * 0.095
    let dotRect = CGRect(
        x: (s - dotDiameter) * 0.5,
        y: cardRect.maxY - s * 0.24,
        width: dotDiameter,
        height: dotDiameter
    )
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: s * 0.055, color: NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 0.95).cgColor)
    NSColor(srgbRed: 0.22, green: 0.88, blue: 0.44, alpha: 1.0).setFill()
    NSBezierPath(ovalIn: dotRect).fill()
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let entries: [(String, Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

var body = Data()
for (ostype, px) in entries {
    guard let png = renderIcon(size: px) else {
        fputs("Failed to render \(ostype) (\(px)px)\n", stderr)
        exit(1)
    }
    body.append(contentsOf: ostype.utf8)
    appendBigEndianUInt32(UInt32(8 + png.count), to: &body)
    body.append(png)
}

var icnsData = Data()
icnsData.append(contentsOf: "icns".utf8)
appendBigEndianUInt32(UInt32(8 + body.count), to: &icnsData)
icnsData.append(body)

try FileManager.default.createDirectory(at: outputICNS.deletingLastPathComponent(), withIntermediateDirectories: true)
try icnsData.write(to: outputICNS)
print("Generated icon at \(outputICNS.path) (\(icnsData.count) bytes)")
