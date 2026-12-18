// Renders the app icon (a generic mouse on a graphite tile) into an AppIcon.appiconset.
// Usage: swift Tools/make-icon.swift <path/to/AppIcon.appiconset>
import AppKit

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let pixels = Int(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: size / 1024, y: size / 1024)

    // Tile on the macOS icon grid (824 pt content, continuous-looking corners).
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    context.addPath(tilePath)
    context.setFillColor(NSColor(srgbRed: 0.13, green: 0.14, blue: 0.16, alpha: 1).cgColor)
    context.fillPath()
    context.restoreGState()
    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    let background = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [
        NSColor(srgbRed: 0.24, green: 0.26, blue: 0.30, alpha: 1).cgColor,
        NSColor(srgbRed: 0.10, green: 0.11, blue: 0.13, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(background, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    context.restoreGState()

    // Mouse body (top view), front at the top.
    let body = CGMutablePath()
    body.move(to: CGPoint(x: 512, y: 812))
    body.addCurve(to: CGPoint(x: 704, y: 590), control1: CGPoint(x: 630, y: 812), control2: CGPoint(x: 708, y: 720))
    body.addCurve(to: CGPoint(x: 688, y: 330), control1: CGPoint(x: 700, y: 480), control2: CGPoint(x: 680, y: 410))
    body.addCurve(to: CGPoint(x: 512, y: 212), control1: CGPoint(x: 676, y: 250), control2: CGPoint(x: 600, y: 212))
    body.addCurve(to: CGPoint(x: 336, y: 330), control1: CGPoint(x: 424, y: 212), control2: CGPoint(x: 348, y: 250))
    body.addCurve(to: CGPoint(x: 320, y: 590), control1: CGPoint(x: 344, y: 410), control2: CGPoint(x: 324, y: 480))
    body.addCurve(to: CGPoint(x: 512, y: 812), control1: CGPoint(x: 316, y: 720), control2: CGPoint(x: 394, y: 812))
    body.closeSubpath()

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    context.addPath(body)
    context.setFillColor(NSColor.white.cgColor)
    context.fillPath()
    context.restoreGState()
    context.saveGState()
    context.addPath(body)
    context.clip()
    let shell = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [
        NSColor(srgbRed: 0.97, green: 0.97, blue: 0.98, alpha: 1).cgColor,
        NSColor(srgbRed: 0.78, green: 0.80, blue: 0.84, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(shell, start: CGPoint(x: 440, y: 812), end: CGPoint(x: 600, y: 212), options: [])
    // Seams: center split of the two buttons and the curved line behind them.
    context.setStrokeColor(NSColor(srgbRed: 0.55, green: 0.58, blue: 0.63, alpha: 1).cgColor)
    context.setLineWidth(7)
    context.setLineCap(.round)
    context.move(to: CGPoint(x: 512, y: 812)); context.addLine(to: CGPoint(x: 512, y: 746))
    context.move(to: CGPoint(x: 512, y: 606)); context.addLine(to: CGPoint(x: 512, y: 560))
    context.strokePath()
    context.move(to: CGPoint(x: 330, y: 560))
    context.addQuadLine(to: CGPoint(x: 694, y: 560), control: CGPoint(x: 512, y: 500))
    context.strokePath()
    context.restoreGState()

    // Scroll wheel in the accent color.
    let wheel = CGRect(x: 488, y: 618, width: 48, height: 120)
    context.addPath(CGPath(roundedRect: wheel, cornerWidth: 24, cornerHeight: 24, transform: nil))
    context.setFillColor(NSColor(srgbRed: 0.16, green: 0.47, blue: 1.0, alpha: 1).cgColor)
    context.fillPath()
    context.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
    context.setLineWidth(5)
    for y in stride(from: 648, through: 708, by: 20) {
        context.move(to: CGPoint(x: 500, y: CGFloat(y))); context.addLine(to: CGPoint(x: 524, y: CGFloat(y)))
    }
    context.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

extension CGContext {
    func addQuadLine(to end: CGPoint, control: CGPoint) {
        addQuadCurve(to: end, control: control)
    }
}

var images: [[String: String]] = []
for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for scale in scales {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let data = drawIcon(size: CGFloat(points * scale)).representation(using: .png, properties: [:])!
        try! data.write(to: outputDirectory.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: outputDirectory.appendingPathComponent("Contents.json"))
print("icon written to \(outputDirectory.path)")
