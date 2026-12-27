import Foundation
import ImageIO
import Testing

struct AppIconTests {
    @Test func retinaSizesAndSharedWindowsArtwork() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let iconset = root.appendingPathComponent("Brand/KeyBeacon.iconset")
        let ico = try Data(contentsOf: root.appendingPathComponent("Windows/assets/KeyBeacon.ico"))
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let suffix = scale == 2 ? "@2x" : ""
                let filename = "icon_\(points)x\(points)\(suffix).png"
                let png = try Data(contentsOf: iconset.appendingPathComponent(filename))
                let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
                let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
                let pixels = points * scale
                #expect(image.width == pixels && image.height == pixels)
                if pixels <= 256 {
                    // The ICO stores PNGs verbatim, including the alpha channel.
                    let shared = ico.range(of: png) != nil
                    #expect(shared, "Windows and macOS differ at \(pixels)px")
                }
            }
        }
    }
}
