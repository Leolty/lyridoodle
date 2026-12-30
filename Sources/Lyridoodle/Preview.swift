import AppKit

/// A neutral surface with just enough of a floor to judge foot contact.
@MainActor final class Preview: NSView {
  var dark: Bool? { didSet { needsDisplay = true } }
  var replay: (() -> Void)?
  var isDark: Bool {
    dark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
  }
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
  override func mouseDown(with event: NSEvent) { replay?() }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
  override func draw(_ dirtyRect: NSRect) {
    let night = isDark
    let top = Style.color(night ? 0x252631 : 0xFAF9F6)
    let bottom = Style.color(night ? 0x343644 : 0xEEEAE3)
    NSGradient(starting: bottom, ending: top)?.draw(in: bounds, angle: 90)
    bounds.clip()
    let floor = NSBezierPath(
      roundedRect: CGRect(x: 14, y: -16, width: bounds.width - 28, height: 33), xRadius: 10,
      yRadius: 10)
    Style.color(night ? 0x454755 : 0xFBFAF8).setFill()
    floor.fill()
    NSColor.white.withAlphaComponent(night ? 0.18 : 0.9).setStroke()
    floor.lineWidth = 1
    floor.stroke()
    let text = "Lyridoodle" as NSString
    let attrs: [NSAttributedString.Key: Any] = [
      .font: Style(family: "Rounded", size: 17).font,
      .foregroundColor: Style.color(night ? 0xF3F0EB : 0x363439),
    ]
    let x = (bounds.width - text.size(withAttributes: attrs).width) / 2
    let y = bounds.height - 35
    text.draw(at: CGPoint(x: x, y: y), withAttributes: attrs)
    let p = NSBezierPath()
    p.move(to: CGPoint(x: x + 36, y: y - 1))
    p.curve(
      to: CGPoint(x: x + 83, y: y - 1.7), controlPoint1: CGPoint(x: x + 72, y: y + 2.3),
      controlPoint2: CGPoint(x: x + 88, y: y + 1))
    p.curve(
      to: CGPoint(x: x + 97, y: y + 1), controlPoint1: CGPoint(x: x + 75, y: y - 5.5),
      controlPoint2: CGPoint(x: x + 91, y: y - 0.2))
    p.lineWidth = 1.65
    p.lineCapStyle = .round
    Style.color(night ? 0xFFBA85 : 0xE78448).setStroke()
    p.stroke()
  }
}
