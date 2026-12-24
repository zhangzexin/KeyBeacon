import AppKit
import CoreGraphics
import Foundation

let rootDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "assets")
try FileManager.default.createDirectory(at: rootDir, withIntermediateDirectories: true)

func hex(_ s: String, alpha: CGFloat = 1.0) -> NSColor {
    var clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.hasPrefix("#") { clean.removeFirst() }
    var val: UInt64 = 0
    Scanner(string: clean).scanHexInt64(&val)
    return NSColor(
        srgbRed: CGFloat((val >> 16) & 0xFF) / 255.0,
        green: CGFloat((val >> 8) & 0xFF) / 255.0,
        blue: CGFloat(val & 0xFF) / 255.0,
        alpha: alpha
    )
}

func makeBitmap(width: Int, height: Int, draw: (CGContext, CGFloat, CGFloat) -> Void) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext
    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)
    cg.interpolationQuality = .high
    draw(cg, CGFloat(width), CGFloat(height))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func drawText(
    _ text: String,
    at point: CGPoint,
    size: CGFloat,
    weight: NSFont.Weight = .regular,
    color: NSColor = .white,
    rounded: Bool = true,
    alignment: NSTextAlignment = .left,
    maxWidth: CGFloat? = nil
) {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    let font: NSFont
    if rounded, let desc = base.fontDescriptor.withDesign(.rounded) {
        font = NSFont(descriptor: desc, size: size) ?? base
    } else {
        font = base
    }
    let style = NSMutableParagraphStyle()
    style.alignment = alignment
    style.lineBreakMode = .byTruncatingTail
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: style
    ]
    let str = NSAttributedString(string: text, attributes: attrs)
    if let maxWidth {
        str.draw(in: CGRect(x: point.x, y: point.y, width: maxWidth, height: size * 1.5))
    } else {
        str.draw(at: point)
    }
}

func textSize(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, rounded: Bool = true) -> CGSize {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    let font: NSFont
    if rounded, let desc = base.fontDescriptor.withDesign(.rounded) {
        font = NSFont(descriptor: desc, size: size) ?? base
    } else {
        font = base
    }
    return (text as NSString).size(withAttributes: [.font: font])
}

func drawSymbol(_ name: String, in rect: CGRect, pointSize: CGFloat, weight: NSFont.Weight = .semibold, color: NSColor) {
    let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else { return }
    let tinted = NSImage(size: sym.size)
    tinted.lockFocus()
    color.setFill()
    NSRect(origin: .zero, size: sym.size).fill()
    sym.draw(in: NSRect(origin: .zero, size: sym.size), from: .zero, operation: .destinationIn, fraction: 1.0)
    tinted.unlockFocus()
    let sz = sym.size
    let scale = min(rect.width / sz.width, rect.height / sz.height, 1.0)
    let w = sz.width * scale
    let h = sz.height * scale
    tinted.draw(in: CGRect(x: rect.midX - w * 0.5, y: rect.midY - h * 0.5, width: w, height: h))
}

func fillRounded(_ rect: CGRect, radius: CGFloat, color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

func strokeRounded(_ rect: CGRect, radius: CGFloat, color: NSColor, width: CGFloat) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    path.lineWidth = width
    color.setStroke()
    path.stroke()
}

func drawDesktopWallpaper(_ cg: CGContext, w: CGFloat, h: CGFloat) {
    let cs = CGColorSpaceCreateDeviceRGB()
    let colors = [
        hex("#0D1220").cgColor,
        hex("#111B2E").cgColor,
        hex("#0A0F1A").cgColor
    ] as CFArray
    if let g = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 0.5, 1]) {
        cg.drawLinearGradient(g, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
    }

    // Subtle atmospheric wallpaper orbs
    let orb1 = [hex("#1E6BFF", alpha: 0.24).cgColor, NSColor.clear.cgColor] as CFArray
    if let g1 = CGGradient(colorsSpace: cs, colors: orb1, locations: [0, 1]) {
        cg.drawRadialGradient(g1, startCenter: CGPoint(x: w * 0.22, y: h * 0.26), startRadius: 0, endCenter: CGPoint(x: w * 0.22, y: h * 0.26), endRadius: w * 0.42, options: [])
    }
    let orb2 = [hex("#7B2CBF", alpha: 0.22).cgColor, NSColor.clear.cgColor] as CFArray
    if let g2 = CGGradient(colorsSpace: cs, colors: orb2, locations: [0, 1]) {
        cg.drawRadialGradient(g2, startCenter: CGPoint(x: w * 0.80, y: h * 0.72), startRadius: 0, endCenter: CGPoint(x: w * 0.80, y: h * 0.72), endRadius: w * 0.36, options: [])
    }
    let orb3 = [hex("#00C7BE", alpha: 0.14).cgColor, NSColor.clear.cgColor] as CFArray
    if let g3 = CGGradient(colorsSpace: cs, colors: orb3, locations: [0, 1]) {
        cg.drawRadialGradient(g3, startCenter: CGPoint(x: w * 0.56, y: h * 0.18), startRadius: 0, endCenter: CGPoint(x: w * 0.56, y: h * 0.18), endRadius: w * 0.28, options: [])
    }
}

func drawMockAppWindow(_ cg: CGContext, rect: CGRect) {
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 42, color: NSColor.black.withAlphaComponent(0.50).cgColor)
    fillRounded(rect, radius: 16, color: hex("#171A21", alpha: 0.94))
    cg.restoreGState()
    strokeRounded(rect, radius: 16, color: NSColor.white.withAlphaComponent(0.11), width: 1.2)

    // Sidebar
    let sidebarW: CGFloat = 210
    cg.saveGState()
    NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16).addClip()
    fillRounded(CGRect(x: rect.minX, y: rect.minY, width: sidebarW, height: rect.height), radius: 0, color: hex("#12151B", alpha: 0.92))
    NSColor.white.withAlphaComponent(0.07).setFill()
    CGRect(x: rect.minX + sidebarW, y: rect.minY, width: 1, height: rect.height).fill()
    cg.restoreGState()

    // Traffic lights
    let dotY = rect.maxY - 26
    for (idx, c) in ["#FF5F57", "#FEBC2E", "#28C840"].enumerated() {
        hex(c).setFill()
        NSBezierPath(ovalIn: CGRect(x: rect.minX + 20 + CGFloat(idx) * 20, y: dotY, width: 12, height: 12)).fill()
    }

    // Sidebar items
    let items = ["Project Overview", "KeyBeaconCore", "IOKitUSBMonitor", "EdgeGlowBorder", "DynamicPillView", "CenterHUDView", "Localization"]
    for (i, label) in items.enumerated() {
        let y = rect.maxY - 78 - CGFloat(i) * 34
        if i == 3 {
            fillRounded(CGRect(x: rect.minX + 12, y: y - 5, width: sidebarW - 24, height: 26), radius: 7, color: hex("#0A84FF", alpha: 0.24))
        }
        drawText(label, at: CGPoint(x: rect.minX + 24, y: y), size: 13.5, weight: i == 3 ? .semibold : .regular, color: i == 3 ? .white : NSColor.white.withAlphaComponent(0.58), rounded: false)
    }

    // Code lines inside main editor pane
    let codeX = rect.minX + sidebarW + 34
    let codeSpecs: [(CGFloat, String, NSColor)] = [
        (0, "import SwiftUI", hex("#FF7AB2")),
        (0, "import KeyBeaconCore", hex("#FF7AB2")),
        (0, "", .clear),
        (0, "struct EdgeGlowBorderView: View {", hex("#6BDFFF")),
        (24, "let palette: ThemePalette", hex("#D8DEE9")),
        (24, "let thickness: Double = 3.0", hex("#A3BE8C")),
        (24, "let glowIntensity: Double = 0.70", hex("#A3BE8C")),
        (0, "", .clear),
        (24, "var body: some View {", hex("#6BDFFF")),
        (48, "TimelineView(.animation(minimumInterval: 1/30)) { ctx in", hex("#EBCB8B")),
        (72, "let prism = AngularGradient(colors: palette.aurora, ...)", hex("#88C0D0")),
        (72, "RoundedRectangle(cornerRadius: cornerRadius)", hex("#D8DEE9")),
        (96, ".strokeBorder(prism, lineWidth: thickness)", hex("#30D158")),
        (48, "}", hex("#EBCB8B")),
        (24, "}", hex("#6BDFFF")),
        (0, "}", hex("#6BDFFF"))
    ]
    for (i, spec) in codeSpecs.enumerated() where !spec.1.isEmpty {
        let y = rect.maxY - 76 - CGFloat(i) * 26
        let lineNum = String(format: "%2d", i + 1)
        drawText(lineNum, at: CGPoint(x: codeX - 18, y: y), size: 12, weight: .regular, color: NSColor.white.withAlphaComponent(0.24), rounded: false)
        let font = NSFont.monospacedSystemFont(ofSize: 13.5, weight: .medium)
        (spec.1 as NSString).draw(at: CGPoint(x: codeX + 16 + spec.0, y: y), withAttributes: [.font: font, .foregroundColor: spec.2])
    }
}

func drawMenuBar(_ cg: CGContext, w: CGFloat, h: CGFloat, barH: CGFloat, active: Bool = true, accentHex: String = "#30D158", rightAnchorIconOffset: CGFloat = 256) {
    let barRect = CGRect(x: 0, y: h - barH, width: w, height: barH)
    fillRounded(barRect, radius: 0, color: hex("#0A0D14", alpha: 0.72))
    NSColor.white.withAlphaComponent(0.10).setFill()
    CGRect(x: 0, y: h - barH, width: w, height: 1).fill()

    // Left menu items
    let menus = ["", "KeyBeacon", "File", "Edit", "View", "Window"]
    drawSymbol("apple.logo", in: CGRect(x: 18, y: h - barH + 8, width: 16, height: 18), pointSize: 14.5, weight: .semibold, color: .white)
    var mx: CGFloat = 48
    for (idx, item) in menus.dropFirst().enumerated() {
        let weight: NSFont.Weight = idx == 0 ? .semibold : .regular
        drawText(item, at: CGPoint(x: mx, y: h - barH + 9), size: 13.5, weight: weight, color: NSColor.white.withAlphaComponent(idx == 0 ? 0.96 : 0.78), rounded: false)
        mx += textSize(item, size: 13.5, weight: weight, rounded: false).width + 20
    }

    // Right status icons
    let iconX = w - rightAnchorIconOffset
    drawSymbol("keyboard.fill", in: CGRect(x: iconX, y: h - barH + 8, width: 24, height: 18), pointSize: 14, weight: .semibold, color: .white)
    if active {
        let dotRect = CGRect(x: iconX + 20, y: h - barH + 19, width: 7.5, height: 7.5)
        hex("#0A0D14", alpha: 0.85).setFill()
        NSBezierPath(ovalIn: dotRect.insetBy(dx: -1.5, dy: -1.5)).fill()
        hex(accentHex).setFill()
        NSBezierPath(ovalIn: dotRect).fill()
    }

    drawSymbol("wifi", in: CGRect(x: iconX + 42, y: h - barH + 9, width: 18, height: 16), pointSize: 13, weight: .medium, color: NSColor.white.withAlphaComponent(0.82))
    drawSymbol("switch.2", in: CGRect(x: iconX + 70, y: h - barH + 9, width: 18, height: 16), pointSize: 13, weight: .medium, color: NSColor.white.withAlphaComponent(0.82))
    drawText("Thu Dec 24  11:20 PM", at: CGPoint(x: iconX + 98, y: h - barH + 9), size: 13, weight: .medium, color: NSColor.white.withAlphaComponent(0.88), rounded: false)
}

func drawDock(_ cg: CGContext, w: CGFloat) {
    let dockW: CGFloat = 390
    let dockH: CGFloat = 54
    let dockRect = CGRect(x: (w - dockW) * 0.5, y: 12, width: dockW, height: dockH)
    fillRounded(dockRect, radius: 18, color: NSColor.white.withAlphaComponent(0.10))
    strokeRounded(dockRect, radius: 18, color: NSColor.white.withAlphaComponent(0.18), width: 0.8)
    let appColors = ["#2B7FFF", "#34C759", "#FF9500", "#AF52DE", "#FF375F", "#5AC8FA", "#64D2FF", "#8E8E93"]
    for (i, c) in appColors.enumerated() {
        let iconRect = CGRect(x: dockRect.minX + 18 + CGFloat(i) * 45, y: dockRect.minY + 9, width: 36, height: 36)
        fillRounded(iconRect, radius: 9, color: hex(c, alpha: 0.86))
        strokeRounded(iconRect, radius: 9, color: NSColor.white.withAlphaComponent(0.25), width: 0.6)
    }
}

func drawBadgeTag(_ text: String, at point: CGPoint, color: NSColor) {
    let sz = textSize(text, size: 12, weight: .semibold)
    let rect = CGRect(x: point.x, y: point.y, width: sz.width + 20, height: 26)
    fillRounded(rect, radius: 13, color: hex("#0A0D14", alpha: 0.72))
    strokeRounded(rect, radius: 13, color: color.withAlphaComponent(0.55), width: 1.0)
    drawText(text, at: CGPoint(x: rect.minX + 10, y: rect.minY + 5.5), size: 12, weight: .semibold, color: .white)
}

// MARK: - 1. Dynamic Frosted Pill
let pillPNG = makeBitmap(width: 1280, height: 720) { cg, w, h in
    drawDesktopWallpaper(cg, w: w, h: h)
    drawMockAppWindow(cg, rect: CGRect(x: 110, y: 102, width: 1060, height: 530))
    drawMenuBar(cg, w: w, h: h, barH: 34, active: true, accentHex: "#30D158")
    drawDock(cg, w: w)

    // Dynamic Frosted Pill tucked below menu bar
    let pillW: CGFloat = 330
    let pillH: CGFloat = 46
    let pillRect = CGRect(x: (w - pillW) * 0.5, y: h - 34 - 16 - pillH, width: pillW, height: pillH)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: NSColor.black.withAlphaComponent(0.52).cgColor)
    fillRounded(pillRect, radius: pillH * 0.5, color: hex("#0C1016", alpha: 0.84))
    cg.restoreGState()

    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 18, color: hex("#30D158", alpha: 0.42).cgColor)
    strokeRounded(pillRect, radius: pillH * 0.5, color: hex("#30D158", alpha: 0.78), width: 1.4)
    cg.restoreGState()

    // Beacon pulse halo + solid dot
    let dotCenter = CGPoint(x: pillRect.minX + 28, y: pillRect.midY)
    hex("#30D158", alpha: 0.28).setFill()
    NSBezierPath(ovalIn: CGRect(x: dotCenter.x - 11, y: dotCenter.y - 11, width: 22, height: 22)).fill()
    hex("#30D158").setFill()
    NSBezierPath(ovalIn: CGRect(x: dotCenter.x - 5.5, y: dotCenter.y - 5.5, width: 11, height: 11)).fill()

    drawSymbol("keyboard.fill", in: CGRect(x: pillRect.minX + 52, y: pillRect.midY - 10, width: 24, height: 20), pointSize: 16, weight: .semibold, color: hex("#30D158"))
    drawText("Mac Studio", at: CGPoint(x: pillRect.minX + 86, y: pillRect.midY - 10), size: 16.5, weight: .semibold, color: .white)
    NSColor.white.withAlphaComponent(0.24).setFill()
    CGRect(x: pillRect.minX + 190, y: pillRect.midY - 9, width: 1.2, height: 18).fill()
    drawText("CYBER01", at: CGPoint(x: pillRect.minX + 206, y: pillRect.midY - 9.5), size: 15, weight: .medium, color: NSColor.white.withAlphaComponent(0.76))

    drawBadgeTag("Style A · Dynamic Frosted Pill", at: CGPoint(x: 24, y: 24), color: hex("#30D158"))
}
try pillPNG.write(to: rootDir.appendingPathComponent("style-pill.png"))

// MARK: - 2. Flush Aurora Edge Glow Border
func drawRainbowBorderStroke(_ cg: CGContext, w: CGFloat, h: CGFloat, strokeWidth: CGFloat, alpha: CGFloat, blurOffset: CGFloat = 0) {
    let cs = CGColorSpaceCreateDeviceRGB()
    let stops: [NSColor] = [
        hex("#00F5FF", alpha: alpha),
        hex("#2E7DFF", alpha: alpha),
        hex("#9D4EDD", alpha: alpha),
        hex("#FF2E93", alpha: alpha),
        hex("#FF5E3A", alpha: alpha),
        hex("#FFCC00", alpha: alpha),
        hex("#00F58A", alpha: alpha),
        hex("#00F5FF", alpha: alpha)
    ]

    let drawEdge: (CGRect, CGPoint, CGPoint, [CGColor]) -> Void = { rect, p0, p1, cols in
        cg.saveGState()
        cg.clip(to: rect)
        if let g = CGGradient(colorsSpace: cs, colors: cols as CFArray, locations: nil) {
            cg.drawLinearGradient(g, start: p0, end: p1, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        cg.restoreGState()
    }

    let t = strokeWidth
    // Top edge (cyan -> blue -> violet -> magenta)
    drawEdge(CGRect(x: 0, y: h - t, width: w, height: t), CGPoint(x: 0, y: h), CGPoint(x: w, y: h), [stops[0].cgColor, stops[1].cgColor, stops[2].cgColor, stops[3].cgColor])
    // Right edge (magenta -> coral -> gold)
    drawEdge(CGRect(x: w - t, y: 0, width: t, height: h), CGPoint(x: w, y: h), CGPoint(x: w, y: 0), [stops[3].cgColor, stops[4].cgColor, stops[5].cgColor])
    // Bottom edge (cyan -> mint -> gold)
    drawEdge(CGRect(x: 0, y: 0, width: w, height: t), CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0), [stops[0].cgColor, stops[6].cgColor, stops[5].cgColor])
    // Left edge (cyan -> blue -> violet -> cyan)
    drawEdge(CGRect(x: 0, y: 0, width: t, height: h), CGPoint(x: 0, y: 0), CGPoint(x: 0, y: h), [stops[0].cgColor, stops[6].cgColor, stops[1].cgColor, stops[0].cgColor])
    _ = blurOffset
}

let borderPNG = makeBitmap(width: 1280, height: 720) { cg, w, h in
    drawDesktopWallpaper(cg, w: w, h: h)
    drawMockAppWindow(cg, rect: CGRect(x: 92, y: 92, width: 1096, height: 550))
    drawMenuBar(cg, w: w, h: h, barH: 34, active: true, accentHex: "#00F5FF")
    drawDock(cg, w: w)

    // Layered tight inward rainbow glow (flush 0pt, never covers sidebar or buttons)
    let bands = 16
    for i in (1...bands).reversed() {
        let frac = CGFloat(i) / CGFloat(bands)
        let alpha = (1.0 - frac) * (1.0 - frac) * 0.28
        drawRainbowBorderStroke(cg, w: w, h: h, strokeWidth: 3.0 + frac * 19.0, alpha: alpha)
    }
    // Crisp outer prismatic rim (flush 0pt)
    drawRainbowBorderStroke(cg, w: w, h: h, strokeWidth: 4.0, alpha: 1.0)
    // Specular inner hairline
    strokeRounded(CGRect(x: 4.0, y: 4.0, width: w - 8.0, height: h - 8.0), radius: 0, color: NSColor.white.withAlphaComponent(0.38), width: 1.0)

    drawBadgeTag("Style B · Flush Aurora Edge Glow (0pt Bezel Hug)", at: CGPoint(x: 28, y: 28), color: hex("#00F5FF"))
}
try borderPNG.write(to: rootDir.appendingPathComponent("style-border.png"))

// MARK: - 3. Center Frosted HUD
let hudPNG = makeBitmap(width: 1280, height: 720) { cg, w, h in
    drawDesktopWallpaper(cg, w: w, h: h)
    drawMockAppWindow(cg, rect: CGRect(x: 110, y: 102, width: 1060, height: 530))
    drawMenuBar(cg, w: w, h: h, barH: 34, active: true, accentHex: "#0A84FF")
    drawDock(cg, w: w)

    let hudW: CGFloat = 316
    let hudH: CGFloat = 232
    let hudRect = CGRect(x: (w - hudW) * 0.5, y: (h - hudH) * 0.5 + 8, width: hudW, height: hudH)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 48, color: NSColor.black.withAlphaComponent(0.62).cgColor)
    fillRounded(hudRect, radius: 34, color: hex("#11151E", alpha: 1.0))
    cg.restoreGState()
    fillRounded(hudRect, radius: 34, color: hex("#151923", alpha: 0.95))
    strokeRounded(hudRect, radius: 34, color: NSColor.white.withAlphaComponent(0.24), width: 1.3)

    // Halo circle
    let haloCenter = CGPoint(x: hudRect.midX, y: hudRect.maxY - 78)
    let cs = CGColorSpaceCreateDeviceRGB()
    let haloCols = [hex("#0A84FF", alpha: 0.42).cgColor, hex("#5AC8FA", alpha: 0.14).cgColor, NSColor.clear.cgColor] as CFArray
    if let g = CGGradient(colorsSpace: cs, colors: haloCols, locations: [0, 0.55, 1]) {
        cg.drawRadialGradient(g, startCenter: haloCenter, startRadius: 6, endCenter: haloCenter, endRadius: 56, options: [])
    }
    strokeRounded(CGRect(x: haloCenter.x - 40, y: haloCenter.y - 40, width: 80, height: 80), radius: 40, color: hex("#5AC8FA", alpha: 0.42), width: 1.4)
    drawSymbol("keyboard.fill", in: CGRect(x: haloCenter.x - 24, y: haloCenter.y - 18, width: 48, height: 36), pointSize: 36, weight: .semibold, color: hex("#5AC8FA"))

    drawText("Keyboard Active", at: CGPoint(x: hudRect.minX, y: hudRect.minY + 68), size: 22, weight: .semibold, color: .white, alignment: .center, maxWidth: hudW)

    // Bottom pill chip inside HUD
    let chipW: CGFloat = 216
    let chipH: CGFloat = 34
    let chipRect = CGRect(x: hudRect.midX - chipW * 0.5, y: hudRect.minY + 24, width: chipW, height: chipH)
    fillRounded(chipRect, radius: chipH * 0.5, color: NSColor.white.withAlphaComponent(0.11))
    hex("#0A84FF").setFill()
    NSBezierPath(ovalIn: CGRect(x: chipRect.minX + 14, y: chipRect.midY - 4.5, width: 9, height: 9)).fill()
    drawText("Mac Studio · CYBER01", at: CGPoint(x: chipRect.minX + 31, y: chipRect.midY - 8.5), size: 14.5, weight: .semibold, color: NSColor.white.withAlphaComponent(0.92))

    drawBadgeTag("Style C · Center Frosted HUD + Menu Bar Dot", at: CGPoint(x: 24, y: 24), color: hex("#0A84FF"))
}
try hudPNG.write(to: rootDir.appendingPathComponent("style-hud.png"))

// MARK: - 4. Control Center Menu Bar Panel (@2x Retina layout, 880x980)
let panelPNG = makeBitmap(width: 880, height: 980) { cg, w, h in
    drawDesktopWallpaper(cg, w: w, h: h)
    // Subtle menu bar at top
    let barH: CGFloat = 56
    fillRounded(CGRect(x: 0, y: h - barH, width: w, height: barH), radius: 0, color: hex("#0B0E16", alpha: 0.78))
    NSColor.white.withAlphaComponent(0.10).setFill()
    CGRect(x: 0, y: h - barH, width: w, height: 2).fill()

    // Status icon highlighted above panel
    let iconX = w * 0.5 - 24
    fillRounded(CGRect(x: iconX - 18, y: h - barH + 8, width: 84, height: 40), radius: 10, color: NSColor.white.withAlphaComponent(0.14))
    drawSymbol("keyboard.fill", in: CGRect(x: iconX, y: h - barH + 12, width: 42, height: 32), pointSize: 26, weight: .semibold, color: .white)
    let dotRect = CGRect(x: iconX + 36, y: h - barH + 34, width: 12, height: 12)
    hex("#0B0E16").setFill()
    NSBezierPath(ovalIn: dotRect.insetBy(dx: -2, dy: -2)).fill()
    hex("#00C7BE").setFill()
    NSBezierPath(ovalIn: dotRect).fill()

    // Top-anchored Control Center panel (320pt * 2 = 640px wide)
    let pW: CGFloat = 640
    let pH: CGFloat = 858
    let pX: CGFloat = (w - pW) * 0.5
    let pY: CGFloat = h - barH - 14 - pH
    let pRect = CGRect(x: pX, y: pY, width: pW, height: pH)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -24), blur: 60, color: NSColor.black.withAlphaComponent(0.62).cgColor)
    fillRounded(pRect, radius: 36, color: hex("#1E222B", alpha: 0.92))
    cg.restoreGState()
    strokeRounded(pRect, radius: 36, color: NSColor.white.withAlphaComponent(0.22), width: 1.5)

    let innerX = pX + 24
    let innerW = pW - 48
    var cursorY = pRect.maxY - 24

    // Helper for module card
    let cardBg = NSColor.white.withAlphaComponent(0.055)
    let cardStroke = NSColor.white.withAlphaComponent(0.09)
    let accent = hex("#00C7BE")

    // --- Card 1: Status Header (height 108) ---
    let c1H: CGFloat = 108
    let c1 = CGRect(x: innerX, y: cursorY - c1H, width: innerW, height: c1H)
    fillRounded(c1, radius: 24, color: cardBg)
    strokeRounded(c1, radius: 24, color: accent.withAlphaComponent(0.32), width: 1.4)

    let iconCircle = CGRect(x: c1.minX + 20, y: c1.midY - 34, width: 68, height: 68)
    fillRounded(iconCircle, radius: 34, color: accent.withAlphaComponent(0.20))
    drawSymbol("keyboard.fill", in: iconCircle.insetBy(dx: 14, dy: 14), pointSize: 28, weight: .semibold, color: accent)

    drawText("Keyboard Active", at: CGPoint(x: c1.minX + 108, y: c1.midY + 4), size: 26, weight: .semibold, color: .white)
    drawText("CYBER01 · Mac Studio", at: CGPoint(x: c1.minX + 108, y: c1.midY - 26), size: 21, weight: .regular, color: NSColor.white.withAlphaComponent(0.62))

    let bRect = CGRect(x: c1.maxX - 134, y: c1.midY - 22, width: 112, height: 44)
    fillRounded(bRect, radius: 22, color: accent.withAlphaComponent(0.16))
    accent.setFill()
    NSBezierPath(ovalIn: CGRect(x: bRect.minX + 16, y: bRect.midY - 6, width: 12, height: 12)).fill()
    drawText("Active", at: CGPoint(x: bRect.minX + 36, y: bRect.midY - 12.5), size: 20, weight: .semibold, color: accent)

    cursorY = c1.minY - 16

    // --- Card 2: Appearance Module (height 280) ---
    let c2H: CGFloat = 280
    let c2 = CGRect(x: innerX, y: cursorY - c2H, width: innerW, height: c2H)
    fillRounded(c2, radius: 24, color: cardBg)
    strokeRounded(c2, radius: 24, color: cardStroke, width: 1.4)

    drawText("Indicator Style", at: CGPoint(x: c2.minX + 20, y: c2.maxY - 46), size: 21, weight: .semibold, color: NSColor.white.withAlphaComponent(0.62))
    let custBtn = CGRect(x: c2.maxX - 138, y: c2.maxY - 54, width: 118, height: 40)
    fillRounded(custBtn, radius: 20, color: NSColor.white.withAlphaComponent(0.08))
    drawText("Custom ⌄", at: CGPoint(x: custBtn.minX, y: custBtn.midY - 13.5), size: 19, weight: .medium, color: NSColor.white.withAlphaComponent(0.75), alignment: .center, maxWidth: custBtn.width)

    let scGap: CGFloat = 16
    let scW = (innerW - 40 - scGap * 2) / 3
    let scH: CGFloat = 136
    let scY = c2.maxY - 68 - scH
    let titles = ["Pill", "Border", "HUD"]
    for i in 0..<3 {
        let sc = CGRect(x: c2.minX + 20 + CGFloat(i) * (scW + scGap), y: scY, width: scW, height: scH)
        let selected = (i == 1)
        fillRounded(sc, radius: 20, color: selected ? accent.withAlphaComponent(0.16) : NSColor.white.withAlphaComponent(0.03))
        if selected { strokeRounded(sc, radius: 20, color: accent.withAlphaComponent(0.55), width: 1.6) }

        let screenBox = CGRect(x: sc.minX + 10, y: sc.maxY - 96, width: sc.width - 20, height: 86)
        fillRounded(screenBox, radius: 14, color: NSColor.black.withAlphaComponent(0.38))
        if i == 0 {
            let mp = CGRect(x: screenBox.midX - 38, y: screenBox.maxY - 26, width: 76, height: 18)
            fillRounded(mp, radius: 9, color: hex("#0B0E14"))
            strokeRounded(mp, radius: 9, color: accent, width: 1.6)
            accent.setFill()
            NSBezierPath(ovalIn: CGRect(x: mp.minX + 8, y: mp.midY - 4, width: 8, height: 8)).fill()
        } else if i == 1 {
            strokeRounded(screenBox.insetBy(dx: 3, dy: 3), radius: 12, color: hex("#00F5FF"), width: 4.0)
            strokeRounded(screenBox.insetBy(dx: 5, dy: 5), radius: 10, color: hex("#FF2E93", alpha: 0.65), width: 2.0)
        } else {
            let mh = CGRect(x: screenBox.midX - 28, y: screenBox.midY - 22, width: 56, height: 44)
            fillRounded(mh, radius: 10, color: hex("#11151E"))
            strokeRounded(mh, radius: 10, color: NSColor.white.withAlphaComponent(0.30), width: 1.2)
            drawSymbol("keyboard.fill", in: mh.insetBy(dx: 14, dy: 12), pointSize: 16, weight: .semibold, color: accent)
        }
        drawText(titles[i], at: CGPoint(x: sc.minX, y: sc.minY + 10), size: 20, weight: selected ? .semibold : .medium, color: selected ? .white : NSColor.white.withAlphaComponent(0.62), alignment: .center, maxWidth: sc.width)
    }

    NSColor.white.withAlphaComponent(0.08).setFill()
    CGRect(x: c2.minX + 20, y: c2.minY + 62, width: innerW - 40, height: 1.5).fill()

    drawText("Accent Theme", at: CGPoint(x: c2.minX + 20, y: c2.minY + 20), size: 21, weight: .semibold, color: NSColor.white.withAlphaComponent(0.62))
    let swatches = ["#30D158", "#0A84FF", "#BF5AF2", "#FF9F0A", "#FF375F", "aurora"]
    for (idx, hexStr) in swatches.enumerated() {
        let sx = c2.maxX - 20 - CGFloat(swatches.count - 1 - idx) * 52 - 36
        let sRect = CGRect(x: sx, y: c2.minY + 14, width: 36, height: 36)
        if hexStr == "aurora" {
            let cs = CGColorSpaceCreateDeviceRGB()
            cg.saveGState()
            NSBezierPath(ovalIn: sRect).addClip()
            if let g = CGGradient(colorsSpace: cs, colors: [hex("#00F5FF").cgColor, hex("#9D4EDD").cgColor, hex("#FF2E93").cgColor, hex("#FFCC00").cgColor] as CFArray, locations: nil) {
                cg.drawLinearGradient(g, start: CGPoint(x: sRect.minX, y: sRect.maxY), end: CGPoint(x: sRect.maxX, y: sRect.minY), options: [])
            }
            cg.restoreGState()
            NSColor.white.setStroke()
            let ring = NSBezierPath(ovalIn: sRect.insetBy(dx: 2, dy: 2))
            ring.lineWidth = 3.5
            ring.stroke()
        } else {
            hex(hexStr).setFill()
            NSBezierPath(ovalIn: sRect).fill()
        }
    }

    cursorY = c2.minY - 16

    // --- Card 3: Watched Devices (height 124) ---
    let c3H: CGFloat = 124
    let c3 = CGRect(x: innerX, y: cursorY - c3H, width: innerW, height: c3H)
    fillRounded(c3, radius: 24, color: cardBg)
    strokeRounded(c3, radius: 24, color: cardStroke, width: 1.4)
    drawText("Watched Devices", at: CGPoint(x: c3.minX + 20, y: c3.maxY - 44), size: 21, weight: .semibold, color: NSColor.white.withAlphaComponent(0.62))
    drawText("Auto-Tracked", at: CGPoint(x: c3.maxX - 246, y: c3.maxY - 43), size: 19, weight: .medium, color: accent)
    let pinRect = CGRect(x: c3.maxX - 96, y: c3.maxY - 50, width: 76, height: 38)
    fillRounded(pinRect, radius: 19, color: accent)
    drawText("Pin", at: CGPoint(x: pinRect.minX, y: pinRect.midY - 14.0), size: 19, weight: .semibold, color: .white, alignment: .center, maxWidth: pinRect.width)

    let tileW = (innerW - 40 - 12) / 2
    let tileH: CGFloat = 54
    let d1 = CGRect(x: c3.minX + 20, y: c3.minY + 18, width: tileW, height: tileH)
    fillRounded(d1, radius: 16, color: accent.withAlphaComponent(0.16))
    strokeRounded(d1, radius: 16, color: accent.withAlphaComponent(0.55), width: 1.6)
    drawSymbol("keyboard.fill", in: CGRect(x: d1.minX + 18, y: d1.midY - 11, width: 22, height: 22), pointSize: 18, weight: .semibold, color: accent)
    drawText("CYBER01", at: CGPoint(x: d1.minX + 52, y: d1.midY - 12.5), size: 21, weight: .semibold, color: .white)

    let d2 = CGRect(x: d1.maxX + 12, y: c3.minY + 18, width: tileW, height: tileH)
    fillRounded(d2, radius: 16, color: NSColor.white.withAlphaComponent(0.06))
    strokeRounded(d2, radius: 16, color: NSColor.white.withAlphaComponent(0.09), width: 1.2)
    drawSymbol("dot.radiowaves.left.and.right", in: CGRect(x: d2.minX + 18, y: d2.midY - 11, width: 22, height: 22), pointSize: 18, weight: .semibold, color: NSColor.white.withAlphaComponent(0.6))
    drawText("USB Receiver", at: CGPoint(x: d2.minX + 52, y: d2.midY - 12.5), size: 21, weight: .medium, color: NSColor.white.withAlphaComponent(0.68))

    cursorY = c3.minY - 16

    // --- Card 4: Displays Module (height 188) ---
    let c4H: CGFloat = 188
    let c4 = CGRect(x: innerX, y: cursorY - c4H, width: innerW, height: c4H)
    fillRounded(c4, radius: 24, color: cardBg)
    strokeRounded(c4, radius: 24, color: cardStroke, width: 1.4)
    drawText("Displays", at: CGPoint(x: c4.minX + 20, y: c4.maxY - 44), size: 21, weight: .semibold, color: NSColor.white.withAlphaComponent(0.62))

    // 4-segment Control Center picker
    let segTrack = CGRect(x: c4.minX + 20, y: c4.maxY - 108, width: innerW - 40, height: 50)
    fillRounded(segTrack, radius: 14, color: NSColor.white.withAlphaComponent(0.08))
    let segs = ["All", "Primary", "Active", "Select"]
    let segW = (segTrack.width - 8) / 4
    for (i, s) in segs.enumerated() {
        let sr = CGRect(x: segTrack.minX + 4 + CGFloat(i) * segW, y: segTrack.minY + 4, width: segW, height: segTrack.height - 8)
        if i == 3 {
            fillRounded(sr, radius: 11, color: accent)
        }
        drawText(s, at: CGPoint(x: sr.minX, y: sr.midY - 14.5), size: 21, weight: i == 3 ? .semibold : .medium, color: i == 3 ? .white : NSColor.white.withAlphaComponent(0.82), alignment: .center, maxWidth: sr.width)
    }

    let m1 = CGRect(x: c4.minX + 20, y: c4.minY + 18, width: tileW, height: tileH)
    fillRounded(m1, radius: 16, color: accent.withAlphaComponent(0.16))
    strokeRounded(m1, radius: 16, color: accent.withAlphaComponent(0.55), width: 1.6)
    drawSymbol("checkmark.circle.fill", in: CGRect(x: m1.minX + 16, y: m1.midY - 11, width: 22, height: 22), pointSize: 18, weight: .semibold, color: accent)
    drawText("DELL U2417H", at: CGPoint(x: m1.minX + 48, y: m1.midY - 12), size: 19, weight: .semibold, color: .white)
    drawText("Primary", at: CGPoint(x: m1.maxX - 78, y: m1.midY - 10.5), size: 16, weight: .medium, color: accent)

    let m2 = CGRect(x: m1.maxX + 12, y: c4.minY + 18, width: tileW, height: tileH)
    fillRounded(m2, radius: 16, color: NSColor.white.withAlphaComponent(0.06))
    strokeRounded(m2, radius: 16, color: NSColor.white.withAlphaComponent(0.09), width: 1.2)
    drawSymbol("display", in: CGRect(x: m2.minX + 16, y: m2.midY - 11, width: 22, height: 22), pointSize: 18, weight: .semibold, color: NSColor.white.withAlphaComponent(0.6))
    drawText("DELL S2417DG", at: CGPoint(x: m2.minX + 48, y: m2.midY - 12), size: 19, weight: .medium, color: NSColor.white.withAlphaComponent(0.68))

    cursorY = c4.minY - 22

    // --- Uniform 60px (30pt @2x) Footer Action Bar ---
    let fH: CGFloat = 60
    let fY = cursorY - fH
    let gap: CGFloat = 12
    let iconBtnW: CGFloat = 60
    let settingsBtnW: CGFloat = 148
    let previewBtnW = innerW - iconBtnW * 2 - settingsBtnW - gap * 3

    let fPreview = CGRect(x: innerX, y: fY, width: previewBtnW, height: fH)
    fillRounded(fPreview, radius: 16, color: accent.withAlphaComponent(0.90))
    strokeRounded(fPreview, radius: 16, color: NSColor.white.withAlphaComponent(0.24), width: 1.3)
    drawSymbol("sparkles", in: CGRect(x: fPreview.midX - 66, y: fPreview.midY - 11, width: 22, height: 22), pointSize: 19, weight: .semibold, color: .white)
    drawText("Preview", at: CGPoint(x: fPreview.midX - 36, y: fPreview.midY - 13), size: 22, weight: .semibold, color: .white)

    let fMute = CGRect(x: fPreview.maxX + gap, y: fY, width: iconBtnW, height: fH)
    fillRounded(fMute, radius: 16, color: NSColor.white.withAlphaComponent(0.09))
    strokeRounded(fMute, radius: 16, color: NSColor.white.withAlphaComponent(0.11), width: 1.2)
    drawSymbol("speaker.wave.2.fill", in: fMute.insetBy(dx: 16, dy: 16), pointSize: 20, weight: .medium, color: .white)

    let fSettings = CGRect(x: fMute.maxX + gap, y: fY, width: settingsBtnW, height: fH)
    fillRounded(fSettings, radius: 16, color: NSColor.white.withAlphaComponent(0.09))
    strokeRounded(fSettings, radius: 16, color: NSColor.white.withAlphaComponent(0.11), width: 1.2)
    drawSymbol("gearshape.fill", in: CGRect(x: fSettings.minX + 20, y: fSettings.midY - 11, width: 22, height: 22), pointSize: 18, weight: .medium, color: .white)
    drawText("Settings", at: CGPoint(x: fSettings.minX + 50, y: fSettings.midY - 13), size: 21, weight: .medium, color: .white)

    let fQuit = CGRect(x: fSettings.maxX + gap, y: fY, width: iconBtnW, height: fH)
    fillRounded(fQuit, radius: 16, color: NSColor.white.withAlphaComponent(0.09))
    strokeRounded(fQuit, radius: 16, color: NSColor.white.withAlphaComponent(0.11), width: 1.2)
    drawSymbol("power", in: fQuit.insetBy(dx: 17, dy: 17), pointSize: 20, weight: .medium, color: .white)
}
try panelPNG.write(to: rootDir.appendingPathComponent("menubar-panel.png"))
print("Rendered 4 showcase screenshots into \(rootDir.path)")
