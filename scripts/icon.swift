import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = graphics
        graphics.cgContext.scaleBy(x: CGFloat(n)/1024, y: CGFloat(n)/1024)
        let base = NSBezierPath(roundedRect: NSRect(x: 90, y: 90, width: 844, height: 844), xRadius: 198, yRadius: 198)
        let gradient = NSGradient(starting: NSColor(srgbRed: 0.36, green: 0.54, blue: 1, alpha: 1),
                                  ending: NSColor(srgbRed: 0.28, green: 0.13, blue: 0.75, alpha: 1))!
        gradient.draw(in: base, angle: -65)
        NSColor.white.set()
        let ring = NSBezierPath(ovalIn: NSRect(x: 271, y: 370, width: 393, height: 393))
        ring.lineWidth = 70
        ring.stroke()
        let handle = NSBezierPath()
        handle.move(to: .init(x: 612, y: 421))
        handle.line(to: .init(x: 765, y: 268))
        handle.lineWidth = 88
        handle.lineCapStyle = .round
        handle.stroke()
        let glint = NSBezierPath()
        glint.move(to: .init(x: 467, y: 694))
        glint.curve(to: .init(x: 591, y: 567), controlPoint1: .init(x: 486,y: 599), controlPoint2: .init(x: 500,y: 586))
        glint.curve(to: .init(x: 467, y: 441), controlPoint1: .init(x: 500,y: 548), controlPoint2: .init(x: 486,y: 535))
        glint.curve(to: .init(x: 343, y: 567), controlPoint1: .init(x: 448,y: 535), controlPoint2: .init(x: 434,y: 548))
        glint.curve(to: .init(x: 467, y: 694), controlPoint1: .init(x: 434,y: 586), controlPoint2: .init(x: 448,y: 599))
        glint.fill()
        NSGraphicsContext.restoreGraphicsState()
        let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(filename))
    }
}
