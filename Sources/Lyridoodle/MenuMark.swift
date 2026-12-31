import AppKit

@MainActor enum MenuMark {
  /// The dachshund of the app icon, in one stroke and one color. The points are those of Tools/icon.html.
  static func image() -> NSImage {
    let back: [(Double, Double)] = [
      (330, 372), (338, 452), (400, 508), (500, 508), (572, 440), (616, 340), (694, 284), (790, 298),
      (866, 344), (900, 392), (880, 446), (820, 472), (764, 504), (738, 566), (736, 620), (736, 740),
    ]
    let belly: [(Double, Double)] = [
      (736, 690), (720, 646), (674, 626), (596, 623), (488, 626), (432, 652), (408, 740),
    ]
    let mark = NSImage(size: NSSize(width: 21, height: 18), flipped: true) { _ in
      NSColor.black.setFill()
      let unit = 0.0282
      func dot(_ x: Double, _ y: Double, _ width: Double) {
        let c = NSPoint(x: 10.5 + (x - 618) * unit, y: 9.2 + (y - 512) * unit)
        NSBezierPath(ovalIn: NSRect(x: c.x - width / 2, y: c.y - width / 2, width: width, height: width)).fill()
      }
      // Thin like a pencil at the tail, wide like a brush from the nose on.
      func draw(_ p: [(Double, Double)], _ width: (Double) -> Double) {
        for i in 0..<p.count - 1 {
          let a = p[max(i - 1, 0)], b = p[i], c = p[i + 1], d = p[min(i + 2, p.count - 1)]
          func at(_ t: Double, _ v: ((Double, Double)) -> Double) -> Double {
            let (a, b, c, d) = (v(a), v(b), v(c), v(d))
            return b + t * ((c - a) / 2 + t * (a - 2.5 * b + 2 * c - d / 2 + t * (1.5 * (b - c) + (d - a) / 2)))
          }
          for step in 0...16 {
            let t = Double(step) / 16
            dot(at(t) { $0.0 }, at(t) { $0.1 }, width((Double(i) + t) / Double(p.count - 1)))
          }
        }
      }
      draw(back) { 1.5 + 1.1 * min(1, max(0, ($0 - 0.2) / 0.4)) }
      draw(belly) { _ in 2.6 }
      return true
    }
    mark.isTemplate = true
    mark.accessibilityDescription = "Lyridoodle"
    return mark
  }
}
