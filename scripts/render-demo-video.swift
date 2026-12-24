import AppKit
import CoreGraphics
import Foundation

// Renders a 12.0s @ 30fps (360 frames) 1280x720 studio-clean KeyBeacon live demo
// directly as raw RGBA bytes to stdout, suitable for piping straight into ffmpeg.

let W = 1280
let H = 720
let FPS = 30.0
let DURATION = 12.0
let TOTAL_FRAMES = Int(FPS * DURATION)

let cs = CGColorSpaceCreateDeviceRGB()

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

func clamp01(_ x: Double) -> Double { min(1.0, max(0.0, x)) }
func smooth(_ x: Double) -> Double { let t = clamp01(x); return t * t * (3.0 - 2.0 * t) }
func easeOutBack(_ x: Double) -> Double {
    let t = clamp01(x)
    let c1 = 1.70158
    let c3 = c1 + 1.0
    return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
}
func fadeInOut(_ t: Double, start: Double, inDur: Double, end: Double, outDur: Double) -> Double {
    if t < start || t > end { return 0 }
    let a = smooth((t - start) / max(0.001, inDur))
    let b = smooth((end - t) / max(0.001, outDur))
    return min(a, b)
}
func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
    a + (b - a) * CGFloat(clamp01(t))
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

var fontCache: [String: NSFont] = [:]
func cachedFont(size: CGFloat, weight: NSFont.Weight, rounded: Bool) -> NSFont {
    let key = "\(size)|\(weight.rawValue)|\(rounded)"
    if let f = fontCache[key] { return f }
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    let f: NSFont
    if rounded, let desc = base.fontDescriptor.withDesign(.rounded) {
        f = NSFont(descriptor: desc, size: size) ?? base
    } else {
        f = base
    }
    fontCache[key] = f
    return f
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
    let font = cachedFont(size: size, weight: weight, rounded: rounded)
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
    let font = cachedFont(size: size, weight: weight, rounded: rounded)
    return (text as NSString).size(withAttributes: [.font: font])
}

var symbolCache: [String: NSImage] = [:]
func drawSymbol(_ name: String, in rect: CGRect, pointSize: CGFloat, weight: NSFont.Weight = .semibold, color: NSColor) {
    let key = "\(name)|\(pointSize)|\(weight.rawValue)|\(color.description)"
    let img: NSImage
    if let cached = symbolCache[key] {
        img = cached
    } else {
        let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else { return }
        let tinted = NSImage(size: sym.size)
        tinted.lockFocus()
        color.setFill()
        NSRect(origin: .zero, size: sym.size).fill()
        sym.draw(in: NSRect(origin: .zero, size: sym.size), from: .zero, operation: .destinationIn, fraction: 1.0)
        tinted.unlockFocus()
        symbolCache[key] = tinted
        img = tinted
    }
    let sz = img.size
    let scale = min(rect.width / sz.width, rect.height / sz.height, 1.0)
    let dw = sz.width * scale
    let dh = sz.height * scale
    img.draw(in: CGRect(x: rect.midX - dw * 0.5, y: rect.midY - dh * 0.5, width: dw, height: dh))
}

// Pre-render static desktop + IDE window + Dock once for ultra-fast rendering
func buildBaseLayer() -> CGImage {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: W * 4, bitsPerPixel: 32
    )!
    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let cg = nsCtx.cgContext
    let w = CGFloat(W), h = CGFloat(H)

    // Wallpaper gradient
    let bg = [hex("#0C111E").cgColor, hex("#111B2E").cgColor, hex("#090E18").cgColor] as CFArray
    if let g = CGGradient(colorsSpace: cs, colors: bg, locations: [0, 0.5, 1]) {
        cg.drawLinearGradient(g, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
    }
    let orbs: [(CGPoint, CGFloat, NSColor)] = [
        (CGPoint(x: w * 0.22, y: h * 0.26), w * 0.42, hex("#1E6BFF", alpha: 0.22)),
        (CGPoint(x: w * 0.80, y: h * 0.72), w * 0.36, hex("#7B2CBF", alpha: 0.20)),
        (CGPoint(x: w * 0.56, y: h * 0.18), w * 0.28, hex("#00C7BE", alpha: 0.13))
    ]
    for (center, r, c) in orbs {
        let cols = [c.cgColor, NSColor.clear.cgColor] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: cols, locations: [0, 1]) {
            cg.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: r, options: [])
        }
    }

    // Mock Swift IDE window
    let winRect = CGRect(x: 110, y: 98, width: 1060, height: 534)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 42, color: NSColor.black.withAlphaComponent(0.50).cgColor)
    fillRounded(winRect, radius: 16, color: hex("#171A21", alpha: 0.94))
    cg.restoreGState()
    strokeRounded(winRect, radius: 16, color: NSColor.white.withAlphaComponent(0.11), width: 1.2)

    let sidebarW: CGFloat = 210
    cg.saveGState()
    NSBezierPath(roundedRect: winRect, xRadius: 16, yRadius: 16).addClip()
    fillRounded(CGRect(x: winRect.minX, y: winRect.minY, width: sidebarW, height: winRect.height), radius: 0, color: hex("#12151B", alpha: 0.92))
    NSColor.white.withAlphaComponent(0.07).setFill()
    CGRect(x: winRect.minX + sidebarW, y: winRect.minY, width: 1, height: winRect.height).fill()
    cg.restoreGState()

    let dotY = winRect.maxY - 26
    for (idx, c) in ["#FF5F57", "#FEBC2E", "#28C840"].enumerated() {
        hex(c).setFill()
        NSBezierPath(ovalIn: CGRect(x: winRect.minX + 20 + CGFloat(idx) * 20, y: dotY, width: 12, height: 12)).fill()
    }
    let items = ["Project Overview", "KeyBeaconCore", "IOKitUSBMonitor", "EdgeGlowBorder", "DynamicPillView", "CenterHUDView", "Localization"]
    for (i, label) in items.enumerated() {
        let y = winRect.maxY - 78 - CGFloat(i) * 34
        if i == 3 {
            fillRounded(CGRect(x: winRect.minX + 12, y: y - 5, width: sidebarW - 24, height: 26), radius: 7, color: hex("#0A84FF", alpha: 0.24))
        }
        drawText(label, at: CGPoint(x: winRect.minX + 24, y: y), size: 13.5, weight: i == 3 ? .semibold : .regular, color: i == 3 ? .white : NSColor.white.withAlphaComponent(0.58), rounded: false)
    }

    let codeX = winRect.minX + sidebarW + 34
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
    let mono = NSFont.monospacedSystemFont(ofSize: 13.5, weight: .medium)
    for (i, spec) in codeSpecs.enumerated() where !spec.1.isEmpty {
        let y = winRect.maxY - 76 - CGFloat(i) * 26
        drawText(String(format: "%2d", i + 1), at: CGPoint(x: codeX - 18, y: y), size: 12, color: NSColor.white.withAlphaComponent(0.24), rounded: false)
        (spec.1 as NSString).draw(at: CGPoint(x: codeX + 16 + spec.0, y: y), withAttributes: [.font: mono, .foregroundColor: spec.2])
    }

    // Clean macOS Dock
    let dockW: CGFloat = 390, dockH: CGFloat = 54
    let dockRect = CGRect(x: (w - dockW) * 0.5, y: 12, width: dockW, height: dockH)
    fillRounded(dockRect, radius: 18, color: NSColor.white.withAlphaComponent(0.10))
    strokeRounded(dockRect, radius: 18, color: NSColor.white.withAlphaComponent(0.18), width: 0.8)
    for (i, c) in ["#2B7FFF", "#34C759", "#FF9500", "#AF52DE", "#FF375F", "#5AC8FA", "#64D2FF", "#8E8E93"].enumerated() {
        let r = CGRect(x: dockRect.minX + 18 + CGFloat(i) * 45, y: dockRect.minY + 9, width: 36, height: 36)
        fillRounded(r, radius: 9, color: hex(c, alpha: 0.86))
        strokeRounded(r, radius: 9, color: NSColor.white.withAlphaComponent(0.25), width: 0.6)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.cgImage!
}

let baseLayer = buildBaseLayer()

// Geometry anchors (bottom-left CoreGraphics coordinates, 1280x720)
let barH: CGFloat = 34
let statusIconCenter = CGPoint(x: CGFloat(W) - 244, y: CGFloat(H) - barH * 0.5)
let panelW: CGFloat = 316
let panelRightX: CGFloat = CGFloat(W) - 18
let panelX: CGFloat = panelRightX - panelW
let panelTopY: CGFloat = CGFloat(H) - barH - 8

// Relative button offsets inside Control Center panel (measured from panel top)
func panelCardCenter(index: Int, topY: CGFloat) -> CGPoint {
    // Card 2 starts 12 + 54 + 8 = 74 below top; style cards start +34, height 68
    let scYTop = topY - 74 - 34
    let gap: CGFloat = 8
    let innerW = panelW - 24
    let scW = (innerW - 20 - gap * 2) / 3
    let cx = panelX + 22 + scW * 0.5 + CGFloat(index) * (scW + gap)
    return CGPoint(x: cx, y: scYTop - 34)
}
func panelSwatchCenter(index: Int, topY: CGFloat) -> CGPoint {
    // Swatch row at 74 + 142 - 19 = 197 below top
    let rowY = topY - 197
    let count = 6
    let right = panelX + panelW - 22
    let cx = right - CGFloat(count - 1 - index) * 26 - 9
    return CGPoint(x: cx, y: rowY)
}
func panelDisplaySelectCenter(topY: CGFloat) -> CGPoint {
    // Card 4 starts at 74 + 142 + 8 + 62 + 8 = 294; segment track at +28, height 25
    let segY = topY - 294 - 28 - 12.5
    let innerW = panelW - 24
    let segW = (innerW - 20 - 4) / 4
    let cx = panelX + 22 + 2 + segW * 3.5
    return CGPoint(x: cx, y: segY)
}

func drawAuroraEdge(_ cg: CGContext, w: CGFloat, h: CGFloat, t: Double, alpha: Double) {
    guard alpha > 0.01 else { return }
    let rainbow: [NSColor] = [
        hex("#00F5FF"), hex("#2E7DFF"), hex("#9D4EDD"), hex("#FF2E93"),
        hex("#FF5E3A"), hex("#FFCC00"), hex("#00F58A"), hex("#00F5FF")
    ]
    let phase = (t * 0.42).truncatingRemainder(dividingBy: 1.0)
    func sampleColor(_ u: Double) -> CGColor {
        let pos = ((u + phase).truncatingRemainder(dividingBy: 1.0)) * Double(rainbow.count - 1)
        let i0 = Int(floor(pos)) % (rainbow.count - 1)
        let i1 = i0 + 1
        let f = CGFloat(pos - floor(pos))
        let c0 = rainbow[i0], c1 = rainbow[i1]
        return NSColor(
            srgbRed: c0.redComponent + (c1.redComponent - c0.redComponent) * f,
            green: c0.greenComponent + (c1.greenComponent - c0.greenComponent) * f,
            blue: c0.blueComponent + (c1.blueComponent - c0.blueComponent) * f,
            alpha: 1.0
        ).cgColor
    }

    let topCols = [sampleColor(0.00), sampleColor(0.14), sampleColor(0.28), sampleColor(0.42)]
    let rightCols = [sampleColor(0.42), sampleColor(0.54), sampleColor(0.66)]
    let botCols = [sampleColor(0.92), sampleColor(0.79), sampleColor(0.66)]
    let leftCols = [sampleColor(0.92), sampleColor(0.96), sampleColor(0.00)]

    func strokeBand(thickness: CGFloat, op: CGFloat) {
        let a = op * CGFloat(alpha)
        let draw: (CGRect, CGPoint, CGPoint, [CGColor]) -> Void = { rect, p0, p1, cols in
            cg.saveGState()
            cg.setAlpha(a)
            cg.clip(to: rect)
            if let g = CGGradient(colorsSpace: cs, colors: cols as CFArray, locations: nil) {
                cg.drawLinearGradient(g, start: p0, end: p1, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            cg.restoreGState()
        }
        draw(CGRect(x: 0, y: h - thickness, width: w, height: thickness), CGPoint(x: 0, y: h), CGPoint(x: w, y: h), topCols)
        draw(CGRect(x: w - thickness, y: 0, width: thickness, height: h), CGPoint(x: w, y: h), CGPoint(x: w, y: 0), rightCols)
        draw(CGRect(x: 0, y: 0, width: w, height: thickness), CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0), botCols)
        draw(CGRect(x: 0, y: 0, width: thickness, height: h), CGPoint(x: 0, y: 0), CGPoint(x: 0, y: h), leftCols)
    }

    let breathe = 0.80 + 0.20 * sin(t * 2.4)
    let bands = 10
    for i in (1...bands).reversed() {
        let frac = CGFloat(i) / CGFloat(bands)
        strokeBand(thickness: 3.0 + frac * 15.0, op: (1.0 - frac) * (1.0 - frac) * 0.26 * CGFloat(breathe))
    }
    strokeBand(thickness: 4.0, op: 1.0)
    strokeRounded(CGRect(x: 4.0, y: 4.0, width: w - 8.0, height: h - 8.0), radius: 0, color: NSColor.white.withAlphaComponent(0.35 * CGFloat(alpha)), width: 0.9)
}

func drawMenuBar(_ cg: CGContext, w: CGFloat, h: CGFloat, active: Bool, dotColor: NSColor, panelOpen: Bool) {
    let barRect = CGRect(x: 0, y: h - barH, width: w, height: barH)
    fillRounded(barRect, radius: 0, color: hex("#0A0D14", alpha: 0.72))
    NSColor.white.withAlphaComponent(0.10).setFill()
    CGRect(x: 0, y: h - barH, width: w, height: 1).fill()

    drawSymbol("apple.logo", in: CGRect(x: 18, y: h - barH + 8, width: 16, height: 18), pointSize: 14.5, weight: .semibold, color: .white)
    var mx: CGFloat = 48
    for (idx, item) in ["KeyBeacon", "File", "Edit", "View", "Window"].enumerated() {
        let wt: NSFont.Weight = idx == 0 ? .semibold : .regular
        drawText(item, at: CGPoint(x: mx, y: h - barH + 9), size: 13.5, weight: wt, color: NSColor.white.withAlphaComponent(idx == 0 ? 0.96 : 0.78), rounded: false)
        mx += textSize(item, size: 13.5, weight: wt, rounded: false).width + 20
    }

    if panelOpen {
        fillRounded(CGRect(x: statusIconCenter.x - 19, y: h - barH + 5, width: 38, height: 24), radius: 6, color: NSColor.white.withAlphaComponent(0.18))
    }
    drawSymbol(active ? "keyboard.fill" : "keyboard", in: CGRect(x: statusIconCenter.x - 12, y: h - barH + 8, width: 24, height: 18), pointSize: 14, weight: .semibold, color: NSColor.white.withAlphaComponent(active ? 1.0 : 0.65))
    if active {
        let dotRect = CGRect(x: statusIconCenter.x + 6, y: h - barH + 19, width: 7.5, height: 7.5)
        hex("#0A0D14", alpha: 0.9).setFill()
        NSBezierPath(ovalIn: dotRect.insetBy(dx: -1.4, dy: -1.4)).fill()
        dotColor.setFill()
        NSBezierPath(ovalIn: dotRect).fill()
    }
    let rx = statusIconCenter.x + 30
    drawSymbol("wifi", in: CGRect(x: rx, y: h - barH + 9, width: 18, height: 16), pointSize: 13, weight: .medium, color: NSColor.white.withAlphaComponent(0.82))
    drawSymbol("switch.2", in: CGRect(x: rx + 28, y: h - barH + 9, width: 18, height: 16), pointSize: 13, weight: .medium, color: NSColor.white.withAlphaComponent(0.82))
    drawText("Thu Dec 24  11:20 PM", at: CGPoint(x: rx + 56, y: h - barH + 9), size: 13, weight: .medium, color: NSColor.white.withAlphaComponent(0.88), rounded: false)
}

func drawDynamicPill(_ cg: CGContext, w: CGFloat, h: CGFloat, t: Double, progress: Double, alpha: Double, accent: NSColor) {
    guard alpha > 0.01 else { return }
    let pillW: CGFloat = 330, pillH: CGFloat = 46
    let slide = CGFloat(1.0 - easeOutBack(progress)) * 18.0
    let pillRect = CGRect(x: (w - pillW) * 0.5, y: h - barH - 16 - pillH + slide, width: pillW, height: pillH)

    cg.saveGState()
    cg.setAlpha(CGFloat(alpha))
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: NSColor.black.withAlphaComponent(0.54).cgColor)
    fillRounded(pillRect, radius: pillH * 0.5, color: hex("#0C1016", alpha: 0.86))
    cg.restoreGState()
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 16, color: accent.withAlphaComponent(0.45).cgColor)
    strokeRounded(pillRect, radius: pillH * 0.5, color: accent.withAlphaComponent(0.80), width: 1.4)
    cg.restoreGState()

    // Expanding beacon radar pulse
    let dotCenter = CGPoint(x: pillRect.minX + 28, y: pillRect.midY)
    let pulsePhase = (t * 0.85).truncatingRemainder(dividingBy: 1.0)
    let ringR = 5.5 + CGFloat(pulsePhase) * 10.0
    accent.withAlphaComponent(CGFloat(1.0 - pulsePhase) * 0.55).setFill()
    NSBezierPath(ovalIn: CGRect(x: dotCenter.x - ringR, y: dotCenter.y - ringR, width: ringR * 2, height: ringR * 2)).fill()
    accent.setFill()
    NSBezierPath(ovalIn: CGRect(x: dotCenter.x - 5.5, y: dotCenter.y - 5.5, width: 11, height: 11)).fill()

    drawSymbol("keyboard.fill", in: CGRect(x: pillRect.minX + 52, y: pillRect.midY - 10, width: 24, height: 20), pointSize: 16, weight: .semibold, color: accent)
    drawText("Mac Studio", at: CGPoint(x: pillRect.minX + 86, y: pillRect.midY - 10), size: 16.5, weight: .semibold, color: .white)
    NSColor.white.withAlphaComponent(0.24).setFill()
    CGRect(x: pillRect.minX + 190, y: pillRect.midY - 9, width: 1.2, height: 18).fill()
    drawText("CYBER01", at: CGPoint(x: pillRect.minX + 206, y: pillRect.midY - 9.5), size: 15, weight: .medium, color: NSColor.white.withAlphaComponent(0.76))
    cg.restoreGState()
}

func drawCenterHUD(_ cg: CGContext, w: CGFloat, h: CGFloat, progress: Double, alpha: Double, accent: NSColor) {
    guard alpha > 0.01 else { return }
    let scale = CGFloat(0.88 + 0.12 * easeOutBack(progress))
    let hudW: CGFloat = 316, hudH: CGFloat = 232
    let hudRect = CGRect(x: (w - hudW) * 0.5, y: (h - hudH) * 0.5 + 8, width: hudW, height: hudH)

    cg.saveGState()
    cg.setAlpha(CGFloat(alpha))
    cg.translateBy(x: hudRect.midX, y: hudRect.midY)
    cg.scaleBy(x: scale, y: scale)
    cg.translateBy(x: -hudRect.midX, y: -hudRect.midY)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 48, color: NSColor.black.withAlphaComponent(0.64).cgColor)
    fillRounded(hudRect, radius: 34, color: hex("#11151E", alpha: 1.0))
    cg.restoreGState()
    fillRounded(hudRect, radius: 34, color: hex("#151923", alpha: 0.95))
    strokeRounded(hudRect, radius: 34, color: NSColor.white.withAlphaComponent(0.24), width: 1.3)

    let haloCenter = CGPoint(x: hudRect.midX, y: hudRect.maxY - 78)
    let haloCols = [accent.withAlphaComponent(0.42).cgColor, accent.withAlphaComponent(0.12).cgColor, NSColor.clear.cgColor] as CFArray
    if let g = CGGradient(colorsSpace: cs, colors: haloCols, locations: [0, 0.55, 1]) {
        cg.drawRadialGradient(g, startCenter: haloCenter, startRadius: 6, endCenter: haloCenter, endRadius: 56, options: [])
    }
    strokeRounded(CGRect(x: haloCenter.x - 40, y: haloCenter.y - 40, width: 80, height: 80), radius: 40, color: accent.withAlphaComponent(0.45), width: 1.4)
    drawSymbol("keyboard.fill", in: CGRect(x: haloCenter.x - 24, y: haloCenter.y - 18, width: 48, height: 36), pointSize: 36, weight: .semibold, color: accent)
    drawText("Keyboard Active", at: CGPoint(x: hudRect.minX, y: hudRect.minY + 68), size: 22, weight: .semibold, color: .white, alignment: .center, maxWidth: hudW)

    let chipW: CGFloat = 216, chipH: CGFloat = 34
    let chipRect = CGRect(x: hudRect.midX - chipW * 0.5, y: hudRect.minY + 24, width: chipW, height: chipH)
    fillRounded(chipRect, radius: chipH * 0.5, color: NSColor.white.withAlphaComponent(0.11))
    accent.setFill()
    NSBezierPath(ovalIn: CGRect(x: chipRect.minX + 14, y: chipRect.midY - 4.5, width: 9, height: 9)).fill()
    drawText("Mac Studio · CYBER01", at: CGPoint(x: chipRect.minX + 31, y: chipRect.midY - 8.5), size: 14.5, weight: .semibold, color: NSColor.white.withAlphaComponent(0.92))
    cg.restoreGState()
}

func drawControlPanel(
    _ cg: CGContext,
    alpha: Double,
    selectedStyle: Int, // 0=Pill, 1=Border, 2=HUD
    selectedThemeIdx: Int, // 1=Blue, 5=Aurora
    accent: NSColor,
    displaysExpanded: Double // 0..1 downward expansion
) {
    guard alpha > 0.01 else { return }
    let expandH = CGFloat(34.0 * smooth(displaysExpanded))
    let pH: CGFloat = 408 + expandH
    let pRect = CGRect(x: panelX, y: panelTopY - pH, width: panelW, height: pH)

    cg.saveGState()
    cg.setAlpha(CGFloat(alpha))
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -14), blur: 32, color: NSColor.black.withAlphaComponent(0.60).cgColor)
    fillRounded(pRect, radius: 18, color: hex("#1E222B", alpha: 0.94))
    cg.restoreGState()
    strokeRounded(pRect, radius: 18, color: NSColor.white.withAlphaComponent(0.22), width: 0.9)

    let innerX = pRect.minX + 12
    let innerW = panelW - 24
    var curY = pRect.maxY - 12
    let cardBg = NSColor.white.withAlphaComponent(0.055)
    let cardStroke = NSColor.white.withAlphaComponent(0.09)

    // Card 1: Status Header (54)
    let c1 = CGRect(x: innerX, y: curY - 54, width: innerW, height: 54)
    fillRounded(c1, radius: 12, color: cardBg)
    strokeRounded(c1, radius: 12, color: accent.withAlphaComponent(0.28), width: 0.8)
    let ic = CGRect(x: c1.minX + 10, y: c1.midY - 17, width: 34, height: 34)
    fillRounded(ic, radius: 17, color: accent.withAlphaComponent(0.20))
    drawSymbol("keyboard.fill", in: ic.insetBy(dx: 7, dy: 7), pointSize: 14, weight: .semibold, color: accent)
    drawText("Keyboard Active", at: CGPoint(x: c1.minX + 54, y: c1.midY + 2), size: 13, weight: .semibold, color: .white)
    drawText("CYBER01 · Mac Studio", at: CGPoint(x: c1.minX + 54, y: c1.midY - 13), size: 10.5, color: NSColor.white.withAlphaComponent(0.62))
    let br = CGRect(x: c1.maxX - 66, y: c1.midY - 11, width: 56, height: 22)
    fillRounded(br, radius: 11, color: accent.withAlphaComponent(0.86))
    NSColor.white.withAlphaComponent(0.95).setFill()
    NSBezierPath(ovalIn: CGRect(x: br.minX + 8, y: br.midY - 3, width: 6, height: 6)).fill()
    drawText("Active", at: CGPoint(x: br.minX + 18, y: br.midY - 6.5), size: 10, weight: .semibold, color: .white)
    curY = c1.minY - 8

    // Card 2: Style + Swatches (142)
    let c2 = CGRect(x: innerX, y: curY - 142, width: innerW, height: 142)
    fillRounded(c2, radius: 12, color: cardBg)
    strokeRounded(c2, radius: 12, color: cardStroke, width: 0.7)
    drawText("Indicator Style", at: CGPoint(x: c2.minX + 10, y: c2.maxY - 22), size: 10.5, weight: .semibold, color: NSColor.white.withAlphaComponent(0.62))
    let cust = CGRect(x: c2.maxX - 68, y: c2.maxY - 27, width: 58, height: 20)
    fillRounded(cust, radius: 10, color: NSColor.white.withAlphaComponent(0.08))
    drawText("Custom ⌄", at: CGPoint(x: cust.minX, y: cust.midY - 6.8), size: 9.5, weight: .medium, color: NSColor.white.withAlphaComponent(0.75), alignment: .center, maxWidth: cust.width)

    let gap: CGFloat = 8
    let scW = (innerW - 20 - gap * 2) / 3
    let scY = c2.maxY - 34 - 68
    for (i, title) in ["Pill", "Border", "HUD"].enumerated() {
        let sc = CGRect(x: c2.minX + 10 + CGFloat(i) * (scW + gap), y: scY, width: scW, height: 68)
        let sel = (i == selectedStyle)
        fillRounded(sc, radius: 10, color: sel ? accent.withAlphaComponent(0.16) : NSColor.white.withAlphaComponent(0.03))
        if sel { strokeRounded(sc, radius: 10, color: accent.withAlphaComponent(0.55), width: 0.9) }
        let sb = CGRect(x: sc.minX + 5, y: sc.maxY - 48, width: sc.width - 10, height: 43)
        fillRounded(sb, radius: 7, color: NSColor.black.withAlphaComponent(0.38))
        if i == 0 {
            let mp = CGRect(x: sb.midX - 19, y: sb.maxY - 13, width: 38, height: 9)
            fillRounded(mp, radius: 4.5, color: hex("#0B0E14"))
            strokeRounded(mp, radius: 4.5, color: accent, width: 0.9)
            accent.setFill()
            NSBezierPath(ovalIn: CGRect(x: mp.minX + 4, y: mp.midY - 2, width: 4, height: 4)).fill()
        } else if i == 1 {
            strokeRounded(sb.insetBy(dx: 1.5, dy: 1.5), radius: 6, color: selectedThemeIdx == 5 ? hex("#00F5FF") : accent, width: 2.0)
            if selectedThemeIdx == 5 { strokeRounded(sb.insetBy(dx: 2.5, dy: 2.5), radius: 5, color: hex("#FF2E93", alpha: 0.65), width: 1.0) }
        } else {
            let mh = CGRect(x: sb.midX - 14, y: sb.midY - 11, width: 28, height: 22)
            fillRounded(mh, radius: 5, color: hex("#11151E"))
            strokeRounded(mh, radius: 5, color: NSColor.white.withAlphaComponent(0.30), width: 0.7)
            drawSymbol("keyboard.fill", in: mh.insetBy(dx: 7, dy: 6), pointSize: 8, weight: .semibold, color: accent)
        }
        drawText(title, at: CGPoint(x: sc.minX, y: sc.minY + 5), size: 10, weight: sel ? .semibold : .medium, color: sel ? .white : NSColor.white.withAlphaComponent(0.62), alignment: .center, maxWidth: sc.width)
    }

    NSColor.white.withAlphaComponent(0.08).setFill()
    CGRect(x: c2.minX + 10, y: c2.minY + 32, width: innerW - 20, height: 0.8).fill()
    drawText("Accent Theme", at: CGPoint(x: c2.minX + 10, y: c2.minY + 10), size: 10.5, weight: .semibold, color: NSColor.white.withAlphaComponent(0.62))
    let swatches = ["#30D158", "#0A84FF", "#BF5AF2", "#FF9F0A", "#FF375F", "aurora"]
    for (idx, hStr) in swatches.enumerated() {
        let sx = c2.maxX - 10 - CGFloat(swatches.count - 1 - idx) * 26 - 18
        let sr = CGRect(x: sx, y: c2.minY + 7, width: 18, height: 18)
        if hStr == "aurora" {
            cg.saveGState()
            NSBezierPath(ovalIn: sr).addClip()
            if let g = CGGradient(colorsSpace: cs, colors: [hex("#00F5FF").cgColor, hex("#9D4EDD").cgColor, hex("#FF2E93").cgColor, hex("#FFCC00").cgColor] as CFArray, locations: nil) {
                cg.drawLinearGradient(g, start: CGPoint(x: sr.minX, y: sr.maxY), end: CGPoint(x: sr.maxX, y: sr.minY), options: [])
            }
            cg.restoreGState()
        } else {
            hex(hStr).setFill()
            NSBezierPath(ovalIn: sr).fill()
        }
        if idx == selectedThemeIdx {
            NSColor.white.setStroke()
            let ring = NSBezierPath(ovalIn: sr.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 1.8
            ring.stroke()
        }
    }
    curY = c2.minY - 8

    // Card 3: Watched Devices (62) — NO duplicate CYBER01!
    let c3 = CGRect(x: innerX, y: curY - 62, width: innerW, height: 62)
    fillRounded(c3, radius: 12, color: cardBg)
    strokeRounded(c3, radius: 12, color: cardStroke, width: 0.7)
    drawText("Watched Devices", at: CGPoint(x: c3.minX + 10, y: c3.maxY - 22), size: 10.5, weight: .semibold, color: NSColor.white.withAlphaComponent(0.62))
    let tw = (innerW - 20 - 6) / 2
    let d1 = CGRect(x: c3.minX + 10, y: c3.minY + 9, width: tw, height: 27)
    fillRounded(d1, radius: 8, color: accent.withAlphaComponent(0.16))
    strokeRounded(d1, radius: 8, color: accent.withAlphaComponent(0.52), width: 0.9)
    drawSymbol("checkmark.circle.fill", in: CGRect(x: d1.minX + 8, y: d1.midY - 5.5, width: 11, height: 11), pointSize: 9.5, weight: .semibold, color: accent)
    drawText("CYBER01", at: CGPoint(x: d1.minX + 24, y: d1.midY - 6.5), size: 10.5, weight: .semibold, color: .white)
    let d2 = CGRect(x: d1.maxX + 6, y: c3.minY + 9, width: tw, height: 27)
    fillRounded(d2, radius: 8, color: NSColor.white.withAlphaComponent(0.06))
    drawSymbol("dot.radiowaves.left.and.right", in: CGRect(x: d2.minX + 8, y: d2.midY - 5.5, width: 11, height: 11), pointSize: 9.5, weight: .semibold, color: NSColor.white.withAlphaComponent(0.6))
    drawText("USB Receiver", at: CGPoint(x: d2.minX + 24, y: d2.midY - 6.5), size: 10.5, weight: .medium, color: NSColor.white.withAlphaComponent(0.70))
    curY = c3.minY - 8

    // Card 4: Displays Module (62 + expandH)
    let c4H: CGFloat = 62 + expandH
    let c4 = CGRect(x: innerX, y: curY - c4H, width: innerW, height: c4H)
    fillRounded(c4, radius: 12, color: cardBg)
    strokeRounded(c4, radius: 12, color: cardStroke, width: 0.7)
    drawText("Displays", at: CGPoint(x: c4.minX + 10, y: c4.maxY - 22), size: 10.5, weight: .semibold, color: NSColor.white.withAlphaComponent(0.62))
    let st = CGRect(x: c4.minX + 10, y: c4.maxY - 53, width: innerW - 20, height: 25)
    fillRounded(st, radius: 7, color: NSColor.white.withAlphaComponent(0.08))
    let segW = (st.width - 4) / 4
    let activeSeg = displaysExpanded > 0.15 ? 3 : 1
    for (i, s) in ["All", "Primary", "Active", "Select"].enumerated() {
        let sr = CGRect(x: st.minX + 2 + CGFloat(i) * segW, y: st.minY + 2, width: segW, height: st.height - 4)
        if i == activeSeg { fillRounded(sr, radius: 5.5, color: accent) }
        drawText(s, at: CGPoint(x: sr.minX, y: sr.midY - 7.2), size: 10.5, weight: i == activeSeg ? .semibold : .medium, color: i == activeSeg ? .white : NSColor.white.withAlphaComponent(0.82), alignment: .center, maxWidth: sr.width)
    }
    if displaysExpanded > 0.15 {
        cg.saveGState()
        cg.setAlpha(CGFloat(alpha * clamp01((displaysExpanded - 0.15) / 0.6)))
        let m1 = CGRect(x: c4.minX + 10, y: c4.minY + 8, width: tw, height: 26)
        fillRounded(m1, radius: 8, color: accent.withAlphaComponent(0.16))
        strokeRounded(m1, radius: 8, color: accent.withAlphaComponent(0.52), width: 0.9)
        drawSymbol("checkmark.circle.fill", in: CGRect(x: m1.minX + 8, y: m1.midY - 5.5, width: 11, height: 11), pointSize: 9.5, weight: .semibold, color: accent)
        drawText("DELL U2417H", at: CGPoint(x: m1.minX + 23, y: m1.midY - 6.2), size: 9.8, weight: .semibold, color: .white)
        drawText("Primary", at: CGPoint(x: m1.maxX - 42, y: m1.midY - 5.8), size: 8.5, weight: .medium, color: accent)

        let m2 = CGRect(x: m1.maxX + 6, y: c4.minY + 8, width: tw, height: 26)
        fillRounded(m2, radius: 8, color: NSColor.white.withAlphaComponent(0.06))
        drawSymbol("display", in: CGRect(x: m2.minX + 8, y: m2.midY - 5.5, width: 11, height: 11), pointSize: 9.5, weight: .semibold, color: NSColor.white.withAlphaComponent(0.6))
        drawText("DELL S2417DG", at: CGPoint(x: m2.minX + 23, y: m2.midY - 6.2), size: 9.8, weight: .medium, color: NSColor.white.withAlphaComponent(0.70))
        cg.restoreGState()
    }
    curY = c4.minY - 10

    // Uniform 30pt Footer Action Bar
    let fY = curY - 30
    let fg: CGFloat = 6
    let fp = CGRect(x: innerX, y: fY, width: innerW - 30 - 74 - 30 - fg * 3, height: 30)
    fillRounded(fp, radius: 8, color: accent.withAlphaComponent(0.90))
    drawSymbol("sparkles", in: CGRect(x: fp.midX - 33, y: fp.midY - 5.5, width: 11, height: 11), pointSize: 9.5, weight: .semibold, color: .white)
    drawText("Preview", at: CGPoint(x: fp.midX - 18, y: fp.midY - 6.8), size: 11, weight: .semibold, color: .white)

    let fm = CGRect(x: fp.maxX + fg, y: fY, width: 30, height: 30)
    fillRounded(fm, radius: 8, color: NSColor.white.withAlphaComponent(0.09))
    drawSymbol("speaker.wave.2.fill", in: fm.insetBy(dx: 8, dy: 8), pointSize: 10, weight: .medium, color: .white)

    let fs = CGRect(x: fm.maxX + fg, y: fY, width: 74, height: 30)
    fillRounded(fs, radius: 8, color: NSColor.white.withAlphaComponent(0.09))
    drawSymbol("gearshape.fill", in: CGRect(x: fs.minX + 10, y: fs.midY - 5.5, width: 11, height: 11), pointSize: 9.5, weight: .medium, color: .white)
    drawText("Settings", at: CGPoint(x: fs.minX + 25, y: fs.midY - 6.8), size: 10.5, weight: .medium, color: .white)

    let fq = CGRect(x: fs.maxX + fg, y: fY, width: 30, height: 30)
    fillRounded(fq, radius: 8, color: NSColor.white.withAlphaComponent(0.09))
    drawSymbol("power", in: fq.insetBy(dx: 8.5, dy: 8.5), pointSize: 10, weight: .medium, color: .white)

    cg.restoreGState()
}

func drawEventToast(_ text: String, alpha: Double, color: NSColor) {
    guard alpha > 0.01 else { return }
    let sz = textSize(text, size: 12.5, weight: .semibold)
    let r = CGRect(x: 24, y: 24, width: sz.width + 28, height: 30)
    fillRounded(r, radius: 15, color: hex("#0A0D14", alpha: 0.84 * CGFloat(alpha)))
    strokeRounded(r, radius: 15, color: color.withAlphaComponent(0.65 * CGFloat(alpha)), width: 1.0)
    color.withAlphaComponent(CGFloat(alpha)).setFill()
    NSBezierPath(ovalIn: CGRect(x: r.minX + 10, y: r.midY - 3.5, width: 7, height: 7)).fill()
    drawText(text, at: CGPoint(x: r.minX + 23, y: r.midY - 7.5), size: 12.5, weight: .semibold, color: NSColor.white.withAlphaComponent(CGFloat(alpha)))
}

func drawCursor(_ cg: CGContext, at pt: CGPoint, clickProgress: Double) {
    // Soft click ripple ring
    if clickProgress > 0 && clickProgress < 1 {
        let r = 6.0 + CGFloat(clickProgress) * 18.0
        let a = CGFloat(1.0 - clickProgress) * 0.65
        NSColor.white.withAlphaComponent(a).setStroke()
        let ring = NSBezierPath(ovalIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
        ring.lineWidth = 2.0
        ring.stroke()
    }
    // Crisp macOS arrow cursor pointing at pt
    let path = NSBezierPath()
    path.move(to: pt)
    path.line(to: CGPoint(x: pt.x, y: pt.y - 18))
    path.line(to: CGPoint(x: pt.x + 5, y: pt.y - 13.5))
    path.line(to: CGPoint(x: pt.x + 8.5, y: pt.y - 20.5))
    path.line(to: CGPoint(x: pt.x + 11.2, y: pt.y - 19.2))
    path.line(to: CGPoint(x: pt.x + 7.6, y: pt.y - 12.2))
    path.line(to: CGPoint(x: pt.x + 13.5, y: pt.y - 12.2))
    path.close()

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: NSColor.black.withAlphaComponent(0.55).cgColor)
    NSColor.black.setFill()
    path.fill()
    cg.restoreGState()
    path.lineWidth = 1.3
    NSColor.white.setStroke()
    path.stroke()
}

// Cursor keyframes (time, point)
let pillPt = panelCardCenter(index: 0, topY: panelTopY)
let borderPt = panelCardCenter(index: 1, topY: panelTopY)
let hudPt = panelCardCenter(index: 2, topY: panelTopY)
let bluePt = panelSwatchCenter(index: 1, topY: panelTopY)
let auroraPt = panelSwatchCenter(index: 5, topY: panelTopY)
let selectPt = panelDisplaySelectCenter(topY: panelTopY)
let restPt = CGPoint(x: 640, y: 290)

let cursorKeys: [(Double, CGPoint)] = [
    (0.0, restPt),
    (1.2, restPt),
    (1.7, statusIconCenter),
    (2.1, statusIconCenter),
    (2.5, pillPt),
    (2.9, pillPt),
    (3.3, CGPoint(x: 640, y: 480)),
    (4.7, CGPoint(x: 640, y: 480)),
    (5.1, statusIconCenter),
    (5.4, statusIconCenter),
    (5.75, bluePt),
    (6.0, bluePt),
    (6.25, hudPt),
    (6.55, hudPt),
    (6.9, CGPoint(x: 640, y: 200)),
    (7.6, CGPoint(x: 640, y: 200)),
    (7.95, statusIconCenter),
    (8.2, statusIconCenter),
    (8.5, borderPt),
    (8.75, borderPt),
    (9.0, auroraPt),
    (9.2, auroraPt),
    (9.5, selectPt),
    (10.3, selectPt),
    (10.7, restPt),
    (12.0, restPt)
]

let clickTimes = [1.82, 2.62, 5.20, 5.82, 6.32, 8.02, 8.56, 9.04, 9.56]

func cursorPosition(at t: Double) -> CGPoint {
    guard let first = cursorKeys.first, let last = cursorKeys.last else { return restPt }
    if t <= first.0 { return first.1 }
    if t >= last.0 { return last.1 }
    for i in 0..<(cursorKeys.count - 1) {
        let a = cursorKeys[i], b = cursorKeys[i + 1]
        if t >= a.0 && t <= b.0 {
            let u = smooth((t - a.0) / max(0.001, b.0 - a.0))
            return CGPoint(x: lerp(a.1.x, b.1.x, u), y: lerp(a.1.y, b.1.y, u))
        }
    }
    return restPt
}

func clickRingProgress(at t: Double) -> Double {
    for ct in clickTimes {
        if t >= ct && t < ct + 0.35 {
            return (t - ct) / 0.35
        }
    }
    return 0
}

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: W * 4, bitsPerPixel: 32
)!
let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
let cg = nsCtx.cgContext
let stdout = FileHandle.standardOutput
let byteCount = W * H * 4

for frameIdx in 0..<TOTAL_FRAMES {
    let t = Double(frameIdx) / FPS

    // Determine live state from choreography timeline
    let isKeyboardActive = (t >= 0.45 && t < 11.15)
    let panelAlpha = max(
        fadeInOut(t, start: 1.85, inDur: 0.16, end: 2.82, outDur: 0.16),
        fadeInOut(t, start: 5.22, inDur: 0.14, end: 6.48, outDur: 0.14),
        fadeInOut(t, start: 8.04, inDur: 0.14, end: 10.50, outDur: 0.18)
    )
    let selectedStyle: Int = (t >= 2.62 && t < 6.32) ? 0 : ((t >= 6.32 && t < 8.56) ? 2 : 1)
    let selectedThemeIdx: Int = (t >= 5.82 && t < 9.04) ? 1 : 5
    let activeAccent: NSColor = (selectedThemeIdx == 1) ? hex("#0A84FF") : hex("#00C7BE")

    let borderAlpha = max(
        fadeInOut(t, start: 0.45, inDur: 0.35, end: 2.75, outDur: 0.25),
        fadeInOut(t, start: 8.56, inDur: 0.28, end: 11.20, outDur: 0.35)
    )
    let pillAlpha = fadeInOut(t, start: 2.78, inDur: 0.22, end: 5.28, outDur: 0.22)
    let pillProg = clamp01((t - 2.78) / 0.42)
    let hudAlpha = fadeInOut(t, start: 6.42, inDur: 0.22, end: 8.12, outDur: 0.24)
    let hudProg = clamp01((t - 6.42) / 0.38)
    let displaysExpanded = t >= 9.56 ? clamp01((t - 9.56) / 0.24) : 0.0

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    cg.clear(CGRect(x: 0, y: 0, width: W, height: H))
    cg.draw(baseLayer, in: CGRect(x: 0, y: 0, width: W, height: H))

    drawMenuBar(cg, w: CGFloat(W), h: CGFloat(H), active: isKeyboardActive, dotColor: activeAccent, panelOpen: panelAlpha > 0.2)
    drawAuroraEdge(cg, w: CGFloat(W), h: CGFloat(H), t: t, alpha: borderAlpha)
    drawDynamicPill(cg, w: CGFloat(W), h: CGFloat(H), t: t, progress: pillProg, alpha: pillAlpha, accent: hex("#00C7BE"))
    drawCenterHUD(cg, w: CGFloat(W), h: CGFloat(H), progress: hudProg, alpha: hudAlpha, accent: hex("#0A84FF"))
    drawControlPanel(cg, alpha: panelAlpha, selectedStyle: selectedStyle, selectedThemeIdx: selectedThemeIdx, accent: activeAccent, displaysExpanded: displaysExpanded)

    // Contextual status toast captions (subtle, clean)
    drawEventToast("USB / KVM Switch → Mac Studio", alpha: fadeInOut(t, start: 0.35, inDur: 0.20, end: 1.75, outDur: 0.25), color: hex("#00F5FF"))
    drawEventToast("Style A · Dynamic Frosted Pill", alpha: fadeInOut(t, start: 2.90, inDur: 0.20, end: 5.05, outDur: 0.22), color: hex("#00C7BE"))
    drawEventToast("Style C · Center Frosted HUD", alpha: fadeInOut(t, start: 6.50, inDur: 0.20, end: 8.00, outDur: 0.22), color: hex("#0A84FF"))
    drawEventToast("Style B · Aurora Border + Multi-Monitor Select", alpha: fadeInOut(t, start: 8.65, inDur: 0.20, end: 10.60, outDur: 0.20), color: hex("#9D4EDD"))
    drawEventToast("Switched Away → Border Fades Out", alpha: fadeInOut(t, start: 10.80, inDur: 0.18, end: 11.85, outDur: 0.20), color: hex("#8E8E93"))

    drawCursor(cg, at: cursorPosition(at: t), clickProgress: clickRingProgress(at: t))
    NSGraphicsContext.restoreGraphicsState()

    if let raw = rep.bitmapData {
        stdout.write(Data(bytesNoCopy: raw, count: byteCount, deallocator: .none))
    }
}
