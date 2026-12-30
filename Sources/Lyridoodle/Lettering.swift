import AppKit
import CoreText

/// Keep paper and dry pigment fixed. Two small, moving masks do all the work
/// between frames. The drawing point is the origin of the cut at the baseline.
@MainActor final class Lettering {
  let root = CALayer(), color = CALayer()
  private let edge = CAShapeLayer(), shine = CAGradientLayer(), settled = CALayer()
  let line: Line
  nonisolated static let pad = 7.0
  let pad = Lettering.pad
  let height: Double
  let style: Style
  let artist: Artist
  let full: Double

  /// A line on paper, and the same line in paint.
  struct Pictures: @unchecked Sendable {
    let paper, paint: CGImage
  }
  /// Drawing a long line can take longer than a frame. Do it here, ahead of
  /// time, and the animation never waits.
  struct Order: @unchecked Sendable {
    let line: Line, font: NSFont, scale: Int, style: Style, artist: Artist
    var height: Double { ceil(font.ascender + 22) }
    var full: Double { line.width + 2 * Lettering.pad }
    func draw() -> Pictures { Pictures(paper: picture(painted: false), paint: picture(painted: true)) }
  }
  private static let desk = DispatchQueue(label: "com.leoii22.Lyridoodle.lettering", qos: .userInitiated)
  static func prepare(_ order: Order, then: @escaping @MainActor @Sendable (Pictures) -> Void) {
    desk.async {
      let made = autoreleasepool { order.draw() }
      DispatchQueue.main.async { MainActor.assumeIsolated { then(made) } }
    }
  }

  convenience init(_ line: Line, font: NSFont, scale: Int, style: Style, artist: Artist) {
    let order = Order(line: line, font: font, scale: scale, style: style, artist: artist)
    self.init(order, order.draw())
  }
  init(_ order: Order, _ pictures: Pictures) {
    let scale = order.scale
    line = order.line
    style = order.style
    artist = order.artist
    height = order.height
    full = order.full
    root.anchorPoint = .zero
    root.position = CGPoint(x: line.x - pad, y: 32)
    root.masksToBounds = true
    root.bounds.size = CGSize(width: full, height: height)
    root.isHidden = true
    for painted in [false, true] {
      let strip = painted ? color : CALayer()
      strip.contentsScale = CGFloat(scale)
      strip.frame = root.bounds
      strip.contents = painted ? pictures.paint : pictures.paper
      root.addSublayer(strip)
    }
    // Specular light never leaves the letter, even over a counter or a space.
    let cutout = CALayer()
    cutout.frame = color.bounds
    cutout.contents = color.contents
    cutout.contentsScale = color.contentsScale
    let glint = CALayer()
    glint.frame = color.bounds
    glint.mask = cutout
    color.addSublayer(glint)
    shine.startPoint = CGPoint(x: 0, y: 0.5)
    shine.endPoint = CGPoint(x: 1, y: 0.5)
    shine.colors = [0.0, 0.10, artist == .brush ? 0.62 : 0.38, 0.05].map {
      CGColor(gray: 1, alpha: $0)
    }
    shine.locations = [0, 0.52, 0.83, 1]
    shine.anchorPoint = CGPoint(x: 1, y: 0)
    shine.bounds.size = CGSize(width: style.size * 1.2, height: height)
    glint.addSublayer(shine)
    edge.contentsScale = CGFloat(scale)
    edge.bounds = root.bounds
    edge.anchorPoint = CGPoint(x: 1, y: 0)
    edge.path = advancingEdge()
    settled.anchorPoint = .zero
    settled.backgroundColor = CGColor(gray: 1, alpha: 1)
    settled.bounds.size.height = height
    edge.addSublayer(settled)
  }

  private func advancingEdge() -> CGPath {
    let p = CGMutablePath()
    p.move(to: .zero)
    let u = style.size / 22
    func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: full + x * u, y: 13 + y * u) }
    p.addLine(to: at(-6, -13 / u))
    p.addQuadCurve(to: at(0, 0), control: at(-2, -5))
    if artist == .brush {
      // The belly of the brush touches first, then the damp bristles catch up.
      p.addCurve(to: at(-2.3, 10), control1: at(-0.15, 7), control2: at(-3, 5))
      p.addCurve(to: at(-10, 26), control1: at(-1, 15), control2: at(-9, 16))
    } else {
      for i in 1...16 {
        let y = Double(i) * 1.48
        p.addLine(to: at(-0.31 * y - [2.0, 3.8, 2.4, 4.4, 3.1][i % 5], y - 0.55))
        p.addLine(to: at(-0.27 * y, y))
      }
    }
    p.addLine(to: CGPoint(x: full - 13, y: height))
    p.addLine(to: CGPoint(x: 0, y: height))
    p.closeSubpath()
    return p
  }

  func show(fill: Double, opacity: Double, until: Double = .infinity, time: Double? = nil) {
    root.isHidden = false
    root.opacity = Float(opacity)
    root.bounds.size.width = max(0, min(full, until - line.x + pad))
    guard root.bounds.width > 0 else {
      root.isHidden = true
      return
    }
    color.isHidden = fill <= line.x
    guard !color.isHidden else { return }
    let complete = fill >= (line.words.last?.right ?? line.right)
    if complete {
      color.mask = nil
      shine.isHidden = true
      return
    }
    if color.mask == nil { color.mask = edge }
    let front = fill - line.x + pad
    edge.position.x = front
    // Settle the last few hatch marks into the previous glyph before a
    // breath. A held space must never leave a half-painted letter hanging.
    if let time, let finished = line.words.last(where: { $0.end <= time }) {
      let dry = min(finished.right, fill)
      settled.bounds.size.width = max(0, full - (fill - dry))
      settled.opacity = Float(ease((time - finished.end) / 0.055))
    } else {
      settled.opacity = 0
    }
    let travel = time.map { fill - line.tip(at: $0 - 0.28) } ?? style.size
    shine.isHidden = travel < 0.05
    shine.bounds.size.width = min(2 * style.size, 10 + travel)
    shine.opacity = Float(ease(travel / 3))
    shine.position.x = front
  }
}

extension Lettering.Order {
  // The grain is paper-sized, independent of the line width. Stroking one
  // giant path of overlapping marks was quadratic on long pencil captions.
  private static let grains = [1, 2, 3, 4].map(grain)
  private static func grain(scale: Int) -> CGImage {
    let ctx = CGContext(data:nil,width:96*scale,height:40*scale,bitsPerComponent:8,bytesPerRow:0,
      space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x:Double(scale),y:Double(scale))
    var seed: UInt32 = 831
    func random() -> Double {
      seed = seed &* 1_664_525 &+ 1_013_904_223
      return Double(seed >> 16) / 65536
    }
    ctx.setLineWidth(0.55)
    ctx.setLineCap(.round)
    for light in [false,true] {
      ctx.setStrokeColor(CGColor(gray:light ? 1:0,alpha:light ? 0.26:0.098))
      for _ in 0..<565 {
        let x = random()*96, y = random()*40
        let length = 0.65 + random()*3.6
        for dx in [0.0,-96] where x+dx+length >= 0 {
          for dy in [0.0,-40] where y+dy+length >= 0 {
            ctx.move(to:CGPoint(x:x+dx,y:y+dy))
            ctx.addLine(to:CGPoint(x:x+dx+length*0.75,y:y+dy+length))
            ctx.strokePath()
          }
        }
      }
    }
    return ctx.makeImage()!
  }

  private func picture(painted: Bool) -> CGImage {
    let ctx = CGContext(
      data: nil, width: Int(full) * scale, height: Int(height) * scale, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    let pad = Lettering.pad
    let fill = painted ? style.ink : style.paper
    func letters(_ color: NSColor) -> CTLine {
      CTLineCreateWithAttributedString(
        NSAttributedString(
          string: line.text,
          attributes: [.font: font, .foregroundColor: color]))
    }
    // One shared keyline keeps the weight constant while pigment crosses each glyph.
    if !painted {
      let edge = style.edge
      ctx.setLineJoin(.round)
      ctx.setLineWidth(2 * style.weight)
      ctx.setStrokeColor(edge.cgColor)
      ctx.setTextDrawingMode(.stroke)
      ctx.setShadow(
        offset: CGSize(width: 0.25, height: -1.15), blur: 2.6, color: CGColor(gray: 0, alpha: 0.57))
      ctx.textPosition = CGPoint(x: pad, y: 13)
      CTLineDraw(letters(edge), ctx)
      ctx.setShadow(offset: .zero, blur: 0, color: nil)
    }
    ctx.setTextDrawingMode(.fill)
    ctx.textPosition = CGPoint(x: pad, y: 13)
    CTLineDraw(letters(Style.color(fill)), ctx)
    if painted {
      // Source-atop preserves the antialiasing of every outline, including
      // Core Text fallback runs. Texture is baked once at display resolution.
      ctx.setBlendMode(.sourceAtop)
      let options: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
      let stops = [Style.color(style.ink).cgColor, Style.color(style.paintEnd).cgColor]
      let tint = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: stops as CFArray,
        locations: nil)!
      ctx.drawLinearGradient(
        tint, start: CGPoint(x: pad, y: 0), end: CGPoint(x: full - pad, y: 0), options: options)
      let base = artist == .brush ? 0.17 : 0.08
      let shades = [
        CGColor(gray: 0, alpha: base), CGColor(gray: 1, alpha: 0),
        CGColor(gray: 1, alpha: artist == .brush ? 0.43 : 0.16), CGColor(gray: 1, alpha: 0.08),
      ]
      let wash = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceGray(), colors: shades as CFArray,
        locations: [0, 0.37, 0.84, 1])!
      ctx.drawLinearGradient(
        wash, start: CGPoint(x: 0, y: 10), end: CGPoint(x: 0, y: 13 + font.capHeight),
        options: options)
      if artist == .pencil {
        let tooth = Self.grains[min(4, max(1, scale)) - 1]
        ctx.draw(tooth,in:CGRect(x:0,y:0,width:96,height:40),byTiling:true)
      } else {
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.23))
        ctx.setLineWidth(0.72)
        for x in stride(from: 0.0, to: full, by: 29) {
          ctx.move(to: CGPoint(x: x, y: 13 + font.xHeight * 0.7))
          ctx.addQuadCurve(
            to: CGPoint(x: x + 21, y: 13 + font.xHeight * 0.78),
            control: CGPoint(x: x + 9, y: 13 + font.xHeight * 0.92))
        }
        ctx.strokePath()
      }
    }
    return ctx.makeImage()!
  }
}
