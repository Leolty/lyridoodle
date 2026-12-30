import AppKit
import CoreText

/// A single credit on the lyric baseline. Take it down before the first pickup,
/// whatever the network or the duration of the instrumental introduction.
@MainActor final class Opening {
  let layer = CALayer()
  private let underline = CAShapeLayer()
  private let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  private let width: Double

  init(track: Recording, style: Style, room: Double, scale: Int) {
    let face = Style(family: "Rounded", size: min(21, style.size)).font
    let credit = NSFont.systemFont(ofSize: face.pointSize * 0.82, weight: .semibold)
    func line(_ s: String, _ font: NSFont) -> CTLine {
      CTLineCreateWithAttributedString(
        NSAttributedString(
          string: s,
          attributes: [
            .font: font, kCTForegroundColorFromContextAttributeName as NSAttributedString.Key: true,
          ]))
    }
    func measure(_ l: CTLine) -> Double { ceil(CTLineGetTypographicBounds(l, nil, nil, nil)) }
    func fit(_ text: String, _ font: NSFont, _ room: Double) -> CTLine {
      let l = line(text, font)
      return CTLineCreateTruncatedLine(l, room, .end, line("…", font)) ?? l
    }
    let artist = fit(track.artist, credit, max(60, room * 0.4))
    let title = fit(track.title, face, max(80, room - measure(artist) - 26))
    width = measure(title)
    let w = Int(width + measure(artist) + 38)
    let ctx = CGContext(
      data: nil, width: w * scale, height: 46 * scale, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: Double(scale), y: Double(scale))
    ctx.setLineJoin(.round)
    ctx.setLineWidth(2.05)
    ctx.setStrokeColor(style.edge.cgColor)
    func draw(_ l: CTLine, x: Double, color: Int) {
      ctx.setShadow(
        offset: CGSize(width: 0, height: -1), blur: 2, color: CGColor(gray: 0, alpha: 0.55))
      ctx.textPosition = CGPoint(x: x, y: 15)
      ctx.setTextDrawingMode(.stroke)
      CTLineDraw(l, ctx)
      ctx.setShadow(offset: .zero, blur: 0, color: nil)
      ctx.setFillColor(Style.color(color).cgColor)
      ctx.textPosition = CGPoint(x: x, y: 15)
      ctx.setTextDrawingMode(.fill)
      CTLineDraw(l, ctx)
    }
    draw(title, x: 6, color: style.paper)
    draw(line("·", face), x: width + 13, color: style.ink)
    draw(artist, x: width + 28, color: style.paintEnd)
    layer.contentsScale = Double(scale)
    layer.anchorPoint = .zero
    layer.bounds.size = CGSize(width: w, height: 46)
    layer.contents = ctx.makeImage()
    layer.isHidden = true
    let path = CGMutablePath()
    let end = min(100, width)
    path.move(to: CGPoint(x: 6, y: 8))
    path.addQuadCurve(to: CGPoint(x: end + 7, y: 9), control: CGPoint(x: end * 0.52, y: 11.5))
    path.addQuadCurve(to: CGPoint(x: end + 1, y: 6.6), control: CGPoint(x: end + 20, y: 8.7))
    underline.path = path
    underline.lineWidth = 1.8
    underline.lineCap = .round
    underline.strokeColor = Style.color(style.ink).cgColor
    underline.fillColor = nil
    underline.shadowOpacity = 0.44
    underline.shadowRadius = 0.85
    underline.shadowOffset = CGSize(width: 0, height: -0.5)
    layer.addSublayer(underline)
  }

  static func opacity(_ time: Double, first: Double) -> Double {
    guard first >= 1.6 else { return 0 }
    let out = min(3.75, first - 0.68)
    return ease((time - 0.08) / 0.25) * (1 - ease((time - out + 0.32) / 0.32))
  }
  @discardableResult
  func present(_ time: Double, first: Double, floor: Double) -> Bool {
    let alpha = Self.opacity(time, first: first)
    layer.isHidden = alpha <= 0
    guard alpha > 0 else { return false }
    layer.opacity = Float(alpha)
    layer.position = CGPoint(x: Score.inset - 6, y: floor + 25 - (reduced ? 0 : 4 * (1 - alpha)))
    underline.strokeEnd = reduced ? 1 : ease((time - 0.33) / 0.66)
    return true
  }
}
