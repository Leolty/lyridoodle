import AppKit
import CoreText

/// Three cached layers per line. The leading edge of the blue layer follows
/// the tip. The outer clip travels the opposite way during the return.
@MainActor
final class Lettering {
  let root = CALayer(), blue = CALayer()
  let line: Line
  let pad = 7.0
  let height: Double
  let style: Style
  let artist: Artist
  let full: Double

  init(_ line: Line, font: NSFont, scale: Int, style: Style, artist: Artist) {
    self.style = style
    self.artist = artist
    self.height = ceil(font.ascender + 22)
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
    let fill = painted ? style.ink : style.paper
    func letters(_ color: NSColor) -> CTLine {
      CTLineCreateWithAttributedString(
        NSAttributedString(
          string: line.text,
          attributes: [.font: font, .foregroundColor: color]))
    }
    // One shared keyline keeps the weight constant while pigment crosses each glyph.
    if !painted {
      let edge = style.edge(for: fill)
      ctx.setLineJoin(.round)
      ctx.setLineWidth(2 * style.weight)
      ctx.setStrokeColor(edge.cgColor)
      ctx.setTextDrawingMode(.stroke)
      ctx.setShadow(
        offset: CGSize(width: 0, height: -1), blur: 3, color: CGColor(gray: 0, alpha: 0.85))
      ctx.textPosition = CGPoint(x: pad, y: 11.5)
      CTLineDraw(letters(edge), ctx)
      ctx.setShadow(offset: .zero, blur: 0, color: nil)
    }
    ctx.setTextDrawingMode(.fill)
    ctx.textPosition = CGPoint(x: pad, y: 11.5)
    CTLineDraw(letters(Style.color(fill)), ctx)
    if painted {
      // Surface finish is baked once into the glyphs, never per video frame.
      ctx.setTextDrawingMode(.clip)
      ctx.textPosition = CGPoint(x: pad, y: 11.5)
      CTLineDraw(letters(Style.color(fill)), ctx)
      ctx.setBlendMode(.sourceAtop)
      if artist == .pencil {
        var seed: UInt32 = 831
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.17))
        for _ in 0..<Int(full * style.size / 4) {
          seed = seed &* 1_664_525 &+ 1_013_904_223
          let x = Double(seed % 10007) / 10007 * full
          let y = Double(seed >> 16) / 65536 * style.size + 9
          ctx.fill(CGRect(x: x, y: y, width: 0.7, height: 0.48))
        }
      } else {
        let colors = [
          CGColor(gray: 0, alpha: 0.12), CGColor(gray: 1, alpha: 0.04),
          CGColor(gray: 1, alpha: 0.33),
        ]
        if let wash = CGGradient(
          colorsSpace: CGColorSpaceCreateDeviceGray(), colors: colors as CFArray,
          locations: [0, 0.54, 1])
        {
          ctx.drawLinearGradient(
            wash, start: CGPoint(x: 0, y: 10), end: CGPoint(x: 0, y: 12 + 0.76 * style.size),
            options: [])
        }
      }
    }
    return ctx.makeImage()!
  }

  func show(fill: Double, opacity: Double, until: Double = .infinity) {
    root.isHidden = false
    root.opacity = Float(opacity)
    root.bounds.size.width = max(0, min(full, until - line.x + pad))
    blue.bounds.size.width = max(0, min(full, fill - line.x + pad))
  }
}
