import Cocoa

let folder = URL(fileURLWithPath: ".build/Rayhoon.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = size * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    let k = CGFloat(n) / 1024
    cg.scaleBy(x: k, y: k)
    let base = NSBezierPath(
      roundedRect: NSRect(x: 99, y: 99, width: 826, height: 826), xRadius: 192, yRadius: 192)
    cg.saveGState()
    cg.setShadow(
      offset: CGSize(width: 0, height: -13), blur: 30,
      color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor.black.setFill()
    base.fill()
    cg.restoreGState()
    NSGradient(
      starting: NSColor(srgbRed: 0.03, green: 0.20, blue: 0.21, alpha: 1),
      ending: NSColor(srgbRed: 0.04, green: 0.49, blue: 0.40, alpha: 1))!.draw(in: base, angle: 80)
    let leaf = NSBezierPath()
    leaf.move(to: NSPoint(x: 312, y: 340))
    leaf.curve(
      to: NSPoint(x: 771, y: 778), controlPoint1: NSPoint(x: 200, y: 706),
      controlPoint2: NSPoint(x: 576, y: 633))
    leaf.curve(
      to: NSPoint(x: 379, y: 300), controlPoint1: NSPoint(x: 798, y: 487),
      controlPoint2: NSPoint(x: 636, y: 236))
    leaf.curve(
      to: NSPoint(x: 624, y: 579), controlPoint1: NSPoint(x: 413, y: 390),
      controlPoint2: NSPoint(x: 525, y: 497))
    leaf.curve(
      to: NSPoint(x: 312, y: 340), controlPoint1: NSPoint(x: 484, y: 516),
      controlPoint2: NSPoint(x: 399, y: 457))
    NSColor(srgbRed: 0.80, green: 1, blue: 0.83, alpha: 1).setFill()
    leaf.fill()
    NSGraphicsContext.current = nil
    let suffix = scale == 1 ? "" : "@2x"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
  }
}
