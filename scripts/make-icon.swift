import AppKit
// Renders the app icon: a rounded square in the chart blue with a white dollar glyph.
let out = CommandLine.arguments[1]
let fm = FileManager.default
try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
for (size, name) in [(16,"16x16"),(32,"16x16@2x"),(32,"32x32"),(64,"32x32@2x"),(128,"128x128"),(256,"128x128@2x"),(256,"256x256"),(512,"256x256@2x"),(512,"512x512"),(1024,"512x512@2x")] {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.09
    let rect = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.23, yRadius: rect.width * 0.23)
    NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.55, blue: 0.93, alpha: 1), ending: NSColor(srgbRed: 0.09, green: 0.34, blue: 0.67, alpha: 1))!.draw(in: path, angle: -90)
    // three ascending bars
    let bw = rect.width * 0.12
    for (i, h) in [0.28, 0.42, 0.58].enumerated() {
        let x = rect.minX + rect.width * (0.22 + Double(i) * 0.2)
        let bar = NSBezierPath(roundedRect: NSRect(x: x, y: rect.minY + rect.height * 0.2, width: bw, height: rect.height * h), xRadius: bw * 0.3, yRadius: bw * 0.3)
        NSColor(white: 1, alpha: i == 2 ? 1 : 0.55).setFill(); bar.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
