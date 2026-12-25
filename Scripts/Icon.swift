import AppKit

for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = side * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(n)/1024, y: CGFloat(n)/1024)
        func tile(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ radius: CGFloat, _ hex: Int) {
            NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius).fill()
        }
        tile(94, 94, 836, 836, 191, 0xF4F9FF)
        tile(158, 158, 335, 708, 119, 0x2979E7)
        tile(528, 496, 338, 370, 111, 0x8264DB)
        tile(528, 158, 152, 303, 72, 0x1EAF9B)
        tile(714, 158, 152, 303, 72, 0xFFB14B)
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/AppIcon.iconset/icon_\(side)x\(side)\(suffix).png"))
    }
}
