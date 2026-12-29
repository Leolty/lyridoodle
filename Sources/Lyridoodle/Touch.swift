import AppKit

/// Wet edge above the glyphs, with a taper that grows on a held note.
@MainActor final class Touch {
  let stroke = CAShapeLayer()
  private let glint = CAShapeLayer()

  init(in layer: CALayer, ink: Int) {
    stroke.zPosition = 3
    stroke.fillColor = Style.color(ink).cgColor
    stroke.shadowColor = Style.color(0x19142C).cgColor
    stroke.shadowOpacity = 0.68
    stroke.shadowOffset = CGSize(width: 0, height: -0.65)
    stroke.shadowRadius = 0.75
    glint.fillColor = NSColor.white.withAlphaComponent(0.79).cgColor
    stroke.addSublayer(glint)
    layer.addSublayer(stroke)
  }
  func draw(x: Double, y: Double, artist: Artist, time: Double, hold: Double, room: Double) {
    let brush = artist == .brush
    let length = min(max(0, room), brush ? 22 + hold * 19 : 14 + hold * 7)
    stroke.isHidden = length < 1
    guard !stroke.isHidden else { return }
    stroke.position = CGPoint(x: x, y: y)
    let bow = (brush ? 1.5 : 0.5) * sin(time * 9)
    let thickness = brush ? 2.8 : 1.76
    let path = CGMutablePath()
    path.move(to: CGPoint(x: -length, y: -3.25))
    path.addQuadCurve(
      to: CGPoint(x: 0.55, y: 0.14), control: CGPoint(x: -length * 0.32, y: bow - 1.05))
    path.addQuadCurve(
      to: CGPoint(x: -length, y: -3.25),
      control: CGPoint(x: -length * 0.28, y: bow - 1.05 - 2 * thickness))
    if brush {
      path.addEllipse(in: CGRect(x: -1.28, y: -1.16, width: 2.8, height: 2.5))
    } else {
      path.addEllipse(in: CGRect(x: -length - 1.3, y: -3.55, width: 0.88, height: 0.83))
    }
    stroke.path = path
    let shine = CGMutablePath()
    shine.addEllipse(in: CGRect(x: -1.1, y: -0.66, width: 1.4, height: 0.8))
    if hold > 0.42 {
      let r = (hold - 0.42) * 3.1
      let cx = 3.35
      let cy = 1.88 + hold
      shine.move(to: CGPoint(x: cx, y: cy + r * 1.45))
      for (dx, dy) in [
        (0.21, 0.21), (1, 0), (0.21, -0.21), (0, -1.45), (-0.21, -0.21), (-1, 0), (-0.21, 0.21),
      ] {
        shine.addLine(to: CGPoint(x: cx + dx * r, y: cy + dy * r))
      }
      shine.closeSubpath()
    }
    glint.path = shine
  }
}

/// Bits of pink rubber or flecks of wet color fall only at the receding edge.
@MainActor final class Flecks {
  let layer = CAShapeLayer()
  func wipe(_ pose: Pose, at x: Double, height: Double, time: Double, ink: Int, strength: Double) {
    guard strength > 0.03 else { return }
    layer.isHidden = false
    layer.opacity = Float(strength)
    layer.fillColor = Style.color(pose.artist == .pencil ? 0xFF8891 : ink).cgColor
    layer.position = CGPoint(x: x, y: height)
    let path = CGMutablePath()
    for i in 0..<5 {
      let t = (time * 2.3 + Double(i) * 0.2).truncatingRemainder(dividingBy: 1)
      let r = (1 - t) * (i.isMultiple(of: 2) ? 1.24 : 0.92)
      let dx = t * (12 + Double(i) * 2)
      let dy = sin(.pi * t) * Double(i) - 10 * t * t
      path.addEllipse(in: CGRect(x: dx - r, y: dy - r, width: 2 * r, height: 2 * r))
    }
    layer.path = path
  }
}

/// One paint bubble, tethered to the sleeping animal's nose.
@MainActor final class Dream {
  let layer = CAShapeLayer()
  private let shine = CAShapeLayer()
  init() {
    layer.lineWidth = 0.74
    layer.strokeColor = NSColor.white.withAlphaComponent(0.84).cgColor
    layer.zPosition = 3
    layer.addSublayer(shine)
    shine.fillColor = NSColor.white.cgColor
  }
  func sleep(_ pose: Pose, floor: Double, ink: Int) {
    let phase = (pose.clock / 2.36).truncatingRemainder(dividingBy: 1)
    let pulse = ease(phase / 0.79) * (1 - ease((phase - 0.9) / 0.1))
    let r = (1.15 + 3.15 * pulse) * pose.still
    let nose = pose.bones()[15].end
    layer.isHidden = false
    layer.opacity = Float(ease((pose.still - 0.32) / 0.61))
    layer.fillColor = Style.color(ink).withAlphaComponent(0.46).cgColor
    layer.position = CGPoint(
      x: pose.center + Double(nose.x) + r * 0.82 + 1.3, y: floor + Double(nose.y) + r * 0.72 + 1.6)
    layer.path = CGPath(
      ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
    shine.path = CGPath(
      ellipseIn: CGRect(x: -r * 0.58, y: r * 0.17, width: r * 0.41, height: r * 0.4), transform: nil
    )
  }
}
