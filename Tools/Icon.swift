import AppKit
import IOSurface
import Metal

// A close-up from the same rig, under a loop of the default ink.
@MainActor enum Icon {
  static func draw(_ dog: CGImage, size: Int) -> CGImage {
    let ctx = CGContext(
      data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let unit = Double(size) / 1024
    ctx.scaleBy(x: unit, y: unit)
    let r = CGRect(x: 100, y: 100, width: 824, height: 824)
    let path = CGPath(roundedRect: r, cornerWidth: 188, cornerHeight: 188, transform: nil)
    ctx.saveGState()
    ctx.setShadow(
      offset: CGSize(width: 0, height: -14 * unit), blur: 19 * unit,
      color: CGColor(gray: 0, alpha: 0.31))
    ctx.addPath(path)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(path)
    ctx.clip()
    let shades = [0xFFAE8E, 0x9561BC, 0x292253, 0x191937].map { Style.color($0).cgColor }
    let gradient = CGGradient(
      colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: shades as CFArray,
      locations: [0, 0.35, 0.84, 1])!
    ctx.drawLinearGradient(
      gradient, start: CGPoint(x: 450, y: 100), end: CGPoint(x: 545, y: 924),
      options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
    func star(_ x: Double, _ y: Double, _ radius: Double) {
      ctx.setFillColor(Style.color(0xFFEEB3).cgColor)
      ctx.move(to: CGPoint(x: x, y: y + radius))
      for (dx, dy) in [(0.77, 0.0), (0, -1), (-0.77, 0), (0, 1)] {
        ctx.addQuadCurve(
          to: CGPoint(x: x + dx * radius, y: y + dy * radius), control: CGPoint(x: x, y: y))
      }
      ctx.fillPath()
    }
    star(228, 626, 42)
    star(723, 834, 32)
    star(839, 322, 44)
    ctx.move(to: CGPoint(x: 206, y: 711))
    ctx.addCurve(
      to: CGPoint(x: 450, y: 765), control1: CGPoint(x: 316, y: 822),
      control2: CGPoint(x: 532, y: 876))
    ctx.addCurve(
      to: CGPoint(x: 404, y: 699), control1: CGPoint(x: 354, y: 621),
      control2: CGPoint(x: 245, y: 678))
    ctx.addCurve(
      to: CGPoint(x: 750, y: 634), control1: CGPoint(x: 523, y: 711),
      control2: CGPoint(x: 660, y: 845))
    ctx.setLineWidth(23)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(Style.color(0x52D7FF).cgColor)
    ctx.strokePath()
    let scale = 20.0
    ctx.draw(
      dog,
      in: CGRect(x: 750 - 95 * scale, y: 634 - 49 * scale, width: 112 * scale, height: 58 * scale))
    ctx.setLineWidth(8)
    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.27))
    ctx.strokePath()
    return ctx.makeImage()!
  }
  static func generate() throws {
    let folder = URL(fileURLWithPath: "build/Lyridoodle.iconset")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var actor = Pose(artist: .pencil, center: 0, clock: 1.23, travel: 11, writing: 1, stride: 0.15)
    actor.attention = 0.22
    let source = Portraits.render(
      [actor], scale: 20, columns: 1, painter: try Painter(scale: 20), transparent: true)
    for points in [16, 32, 128, 256, 512] {
      for scale in [1, 2] {
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        let bitmap = NSBitmapImageRep(cgImage: draw(source, size: points * scale))
        try bitmap.representation(using: .png, properties: [:])!.write(
          to: folder.appendingPathComponent(name))
      }
    }
  }
}
