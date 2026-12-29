import AppKit
import CoreText

/// Three cached layers per line. The leading edge of the blue layer follows
/// the tip. The outer clip travels the opposite way during the return.
@MainActor
final class Lettering {
  let root = CALayer(), blue = CALayer()
  let line: Line
  let pad = 7.0
  let height = 39.0
  let full: Double

  init(_ line: Line, font: NSFont, scale: Int) {
    self.line = line
    full = line.width + 2 * pad
    root.anchorPoint = .zero
    root.position = CGPoint(x: line.x - pad, y: 32)
    root.masksToBounds = true
    root.bounds.size = CGSize(width: full, height: height)
    root.isHidden = true
    for painted in [false, true] {
      let strip = painted ? blue : CALayer()
      strip.anchorPoint = .zero
      strip.bounds = root.bounds
      strip.masksToBounds = true
      let layer = CALayer()
      layer.contentsScale = CGFloat(scale)
      layer.frame = strip.bounds
      layer.contents = picture(font, scale: scale, painted: painted)
      strip.addSublayer(layer)
      root.addSublayer(strip)
    }
  }

  private func picture(_ font: NSFont, scale: Int, painted: Bool) -> CGImage {
    let ctx = CGContext(
      data: nil, width: Int(full) * scale, height: Int(height) * scale, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    let ink = NSColor(srgbRed: 0.14, green: 0.79, blue: 1, alpha: 1)
    func letters(_ color: NSColor) -> CTLine {
      CTLineCreateWithAttributedString(
        NSAttributedString(
          string: line.text,
          attributes: [.font: font, .foregroundColor: color]))
    }
    let edge = NSColor(srgbRed: 0.055, green: 0.067, blue: 0.11, alpha: 0.96)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(3.1)
    ctx.setStrokeColor(edge.cgColor)
    ctx.setTextDrawingMode(.stroke)
    ctx.setShadow(
      offset: CGSize(width: 0, height: -1), blur: 3, color: CGColor(gray: 0, alpha: 0.85))
    ctx.textPosition = CGPoint(x: pad, y: 11.5)
    CTLineDraw(letters(edge), ctx)
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.setTextDrawingMode(.fill)
    ctx.textPosition = CGPoint(x: pad, y: 11.5)
    CTLineDraw(letters(painted ? ink : .white), ctx)
    return ctx.makeImage()!
  }

  func show(fill: Double, opacity: Double, until: Double = .infinity) {
    root.isHidden = false
    root.opacity = Float(opacity)
    root.bounds.size.width = max(0, min(full, until - line.x + pad))
    blue.bounds.size.width = max(0, min(full, fill - line.x + pad))
  }
}
