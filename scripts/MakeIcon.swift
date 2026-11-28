import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let context = NSGraphicsContext.current!.cgContext
        context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        let rect = NSRect(x: 80, y: 80, width: 864, height: 864)
        let shape = NSBezierPath(roundedRect: rect, xRadius: 200, yRadius: 200)
        NSGradient(starting: NSColor(calibratedRed: 0.06, green: 0.14, blue: 0.32, alpha: 1),
                   ending: NSColor(calibratedRed: 0.05, green: 0.54, blue: 0.84, alpha: 1))!.draw(in: shape, angle: 45)
        NSColor(calibratedRed: 0.8, green: 0.96, blue: 1, alpha: 1).setStroke()
        let wave = NSBezierPath()
        wave.lineWidth = 48
        wave.lineCapStyle = .round
        wave.lineJoinStyle = .round
        wave.move(to: NSPoint(x: 228, y: 512))
        for point in [NSPoint(x: 340, y: 512), NSPoint(x: 416, y: 690), NSPoint(x: 520, y: 334), NSPoint(x: 624, y: 652), NSPoint(x: 698, y: 512), NSPoint(x: 796, y: 512)] {
            wave.line(to: point)
        }
        wave.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let data = bitmap.representation(using: .png, properties: [:])!
        let suffix = scale == 2 ? "@2x" : ""
        try data.write(to: directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
