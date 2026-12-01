import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fatalError("Usage: swift scripts/generate-icon.swift /path/to/AppIcon.iconset")
}
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ rgb: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius)
}

func circle(_ x: CGFloat, _ y: CGFloat, _ diameter: CGFloat) -> NSBezierPath {
    NSBezierPath(ovalIn: CGRect(x: x, y: y, width: diameter, height: diameter))
}

func drawIcon() {
    let tile = rounded(101, 101, 822, 822, 184)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = CGSize(width: 0, height: -12)
    shadow.shadowBlurRadius = 26
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.26)
    shadow.set()
    color(0x17234B).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(starting: color(0x365CE0), ending: color(0x142348))?.draw(in: tile, angle: -58)
    NSColor.white.withAlphaComponent(0.2).setStroke()
    tile.lineWidth = 3
    tile.stroke()

    let pad = NSBezierPath()
    pad.move(to: CGPoint(x: 341, y: 635))
    pad.curve(to: CGPoint(x: 246, y: 555), controlPoint1: CGPoint(x: 287, y: 635), controlPoint2: CGPoint(x: 259, y: 608))
    pad.line(to: CGPoint(x: 211, y: 421))
    pad.curve(to: CGPoint(x: 310, y: 388), controlPoint1: CGPoint(x: 193, y: 351), controlPoint2: CGPoint(x: 261, y: 340))
    pad.line(to: CGPoint(x: 371, y: 449))
    pad.line(to: CGPoint(x: 443, y: 449))
    pad.line(to: CGPoint(x: 503, y: 389))
    pad.curve(to: CGPoint(x: 602, y: 422), controlPoint1: CGPoint(x: 552, y: 341), controlPoint2: CGPoint(x: 620, y: 351))
    pad.line(to: CGPoint(x: 568, y: 555))
    pad.curve(to: CGPoint(x: 474, y: 635), controlPoint1: CGPoint(x: 555, y: 608), controlPoint2: CGPoint(x: 528, y: 635))
    pad.close()
    NSGradient(starting: color(0xF7FBFF), ending: color(0xC8D9FF))?.draw(in: pad, angle: -90)

    color(0x283D7C).setFill()
    rounded(309, 493, 24, 79, 8).fill()
    rounded(282, 520, 78, 24, 8).fill()
    for (x, y) in [(488.0, 554.0), (488.0, 497.0), (459.0, 526.0), (517.0, 526.0)] {
        circle(x, y, 25).fill()
    }

    let mouse = rounded(656, 376, 146, 263, 73)
    NSGradient(starting: color(0x9CF4F0), ending: color(0x49C6D7))?.draw(in: mouse, angle: -90)
    color(0x1F5781).setFill()
    rounded(720, 540, 18, 55, 9).fill()
}

func png(size: Int) -> Data {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    let transform = NSAffineTransform()
    transform.scale(by: CGFloat(size) / 1024)
    transform.concat()
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return image.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        try png(size: size * scale).write(to: output.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
