import AppKit

/// Draw the miniature landscape once at the screen's backing scale.
/// The normal Dock stage sits on top, so a swatch shows the real ink.
@MainActor final class Twilight: NSView {
  var replay: (() -> Void)?
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .button }
  override func accessibilityPerformPress() -> Bool {
    replay?()
    return true
  }
  override var mouseDownCanMoveWindow: Bool { false }
  override func mouseDown(with event: NSEvent) { replay?() }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
  override func draw(_ dirtyRect: NSRect) {
    let w = bounds.width
    let h = bounds.height
    let sky = NSGradient(
      colors: [0xFFD79D, 0xF09887, 0x995CA6, 0x494184, 0x221F4E, 0x181735].map(Style.color),
      atLocations: [0, 0.18, 0.38, 0.67, 0.87, 1], colorSpace: .deviceRGB)!
    sky.draw(in: bounds, angle: 90)
    func color(_ value: Int, _ a: Double = 1) -> NSColor {
      Style.color(value).withAlphaComponent(a)
    }
    func path(_ draw: (NSBezierPath) -> Void, _ tint: NSColor) {
      let p = NSBezierPath()
      draw(p)
      tint.setFill()
      p.fill()
    }
    func circle(_ x: Double, _ y: Double, _ r: Double, _ tint: NSColor) {
      tint.setFill()
      NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }
    for i in 1...147 {
      let x = (Double(i) * 199.39).truncatingRemainder(dividingBy: w)
      let y = 48 + (Double(i * i) * 12.17).truncatingRemainder(dividingBy: h - 48)
      if x > 150 && x < 364 && y > 109 { continue }
      circle(x, y, i % 9 == 0 ? 0.92 : 0.52, color(0xFFF1D9, 0.26 + Double(i % 9) * 0.074))
    }
    func spark(_ x: Double, _ y: Double, _ r: Double) {
      path(
        { p in
          p.move(to: .init(x: x, y: y + r))
          for (dx, dy) in [
            (0.23, 0.20), (0.82, 0), (0.23, -0.20), (0, -1), (-0.23, -0.20), (-0.82, 0),
            (-0.23, 0.20),
          ] {
            p.line(to: .init(x: x + dx * r, y: y + dy * r))
          }
        }, color(0xFFF3C9))
    }
    for (x, y, r) in [
      (47.0, 111.0, 3.6), (116, 142, 4.1), (373, 122, 3.7), (456, 83, 2.3), (63, 75, 2.4),
      (397, 157, 2.5), (338, 160, 2.2),
    ] { spark(x, y, r) }
    // A hand-cut crescent and its reflection out on the water.
    let moon = NSBezierPath()
    moon.move(to: .init(x: 434, y: 152))
    moon.curve(
      to: .init(x: 448, y: 133), controlPoint1: .init(x: 412, y: 149),
      controlPoint2: .init(x: 431, y: 111))
    moon.curve(
      to: .init(x: 434, y: 152), controlPoint1: .init(x: 437, y: 128),
      controlPoint2: .init(x: 428, y: 142))
    let glow = NSShadow()
    glow.shadowBlurRadius = 15
    glow.shadowColor = color(0xFFCD77, 0.65)
    NSGraphicsContext.saveGraphicsState()
    glow.set()
    color(0xFFF0BA).setFill()
    moon.fill()
    NSGraphicsContext.restoreGraphicsState()
    for (i, palette) in [0xAE6093, 0x845087, 0x493966].enumerated() {
      let n = Double(i)
      path(
        { p in
          p.move(to: .zero)
          for j in 0...Int(ceil(w / 2)) {
            let x = Double(j) * 2
            let y =
              42 - 10 * n + sin(x * 0.026 + n * 2) * 7 + sin(x * 0.047 + n) * 4 + cos(x * 0.13 + n)
              * 0.65 + pow(abs(x - 243) / 249, 3) * 21
            p.line(to: .init(x: x, y: y))
          }
          p.line(to: .init(x: w, y: 0))
        }, color(palette, 0.82))
    }
    func pine(_ x: Double, _ y: Double, _ height: Double) {
      path(
        { p in
          p.move(to: .init(x: x, y: y + height))
          for sign in [-1.0, 1.0] {
            for k in 1...6 {
              let j = sign < 0 ? k : 7 - k
              let t = Double(j) / 6
              let dx = height * sign * t * 0.245
              let dy = height * (1 - t)
              p.line(to: .init(x: x + dx * (j % 2 == 0 ? 1 : 0.56), y: y + dy))
            }
          }
        }, color(0x302C55))
    }
    for x in [2.0, 10, 17, 24, 32, 467, 476, 487, 495, 501] { pine(x, 15, 23 + cos(x * 2.1) * 13) }
    color(0x282342).setFill()
    NSRect(x: 0, y: 0, width: w, height: 15).fill()
    color(0xFFE4C7, 0.54).setFill()
    NSRect(x: 0, y: 15, width: w, height: 0.8).fill()
    for i in 1...10 {
      let x = 422 + sin(Double(i) * 1.82) * 13
      color(0xF8B5A9, 0.29 - Double(i) * 0.02).setFill()
      NSRect(x: x, y: 15 - Double(i) * 1.42, width: 1.4 * Double(12 - i), height: 0.7).fill()
    }
    let title = NSMutableAttributedString(
      string: "Lyridoodle",
      attributes: [
        .font: Style(family: "Rounded", size: 27).font, .foregroundColor: color(0xFFFAEE),
        .kern: -0.67,
      ])
    title.addAttribute(
      .foregroundColor, value: color(0x76E1FF), range: NSRange(location: 4, length: 6))
    let x = (w - title.size().width) / 2
    title.draw(at: .init(x: x, y: h - 58))
    let flourish = NSBezierPath()
    flourish.move(to: .init(x: w / 2 - 10, y: h - 61))
    flourish.curve(
      to: .init(x: w - x - 12, y: h - 62), controlPoint1: .init(x: w / 2 + 10, y: h - 53),
      controlPoint2: .init(x: w - x - 15, y: h - 64))
    flourish.curve(
      to: .init(x: w - x - 9, y: h - 59), controlPoint1: .init(x: w - x + 5, y: h - 62),
      controlPoint2: .init(x: w - x + 1, y: h - 55))
    flourish.curve(
      to: .init(x: w - x + 10, y: h - 61), controlPoint1: .init(x: w - x - 18, y: h - 64),
      controlPoint2: .init(x: w - x - 5, y: h - 66))
    flourish.lineWidth = 1.75
    flourish.lineCapStyle = .round
    color(0x76E1FF).setStroke()
    flourish.stroke()
  }
}
