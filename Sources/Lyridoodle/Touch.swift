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
  /// Let a stroke remain on its own syllable, then pull the tail of
  /// the stroke up to the tool as the word finishes. Pure time sampling
  /// makes seeking, pausing and frame drops deterministic.
  func draw(line: Line, cue: Cue, y: Double) {
    let x = cue.tip
    let time = cue.time
    let hold = cue.lift
    let brush = cue.artist == .brush
    guard let word = line.words.first(where: { $0.start <= time && $0.end > time }) else {
      stroke.isHidden = true
      return
    }
    let phase = unit((time - word.start) / (word.end - word.start))
    let run = max(0, x - word.left)
    let length = min(run, brush ? 58 : 46) * (1 - ease((phase - 0.76) / 0.24))
    stroke.isHidden = length < 1
    guard !stroke.isHidden else { return }
    stroke.position = CGPoint(x: x, y: y)
    let path = CGMutablePath()
    let shine = CGMutablePath()
    let lift = sin(.pi * phase)
    if brush {
      let bend = 1.8 + hold * 1.6
      path.move(to: CGPoint(x: -length, y: -1.7))
      path.addCurve(
        to: CGPoint(x: 0.8, y: 0.28), control1: CGPoint(x: -length * 0.62, y: -1.5 - bend),
        control2: CGPoint(x: -length * 0.26, y: -1.9))
      path.addCurve(
        to: CGPoint(x: -length, y: -1.7), control1: CGPoint(x: -length * 0.25, y: -5.8 - lift),
        control2: CGPoint(x: -length * 0.56, y: -2.7 - bend))
      // A second, fine bristle runs just below the wet edge.
      if length > 9 {
        path.move(to: CGPoint(x: -length * 0.84, y: -3.9))
        path.addQuadCurve(to: CGPoint(x: -2, y: -2.0), control: CGPoint(x: -length * 0.37, y: -7.3))
        path.addQuadCurve(
          to: CGPoint(x: -length * 0.84, y: -3.9), control: CGPoint(x: -length * 0.37, y: -6.2))
      }
      path.addEllipse(in: CGRect(x: -1.18, y: -1.26, width: 2.66, height: 2.45))
    } else {
      // Two thin pencil passes, with pressure falling off at the heel.
      let bow = 0.42 * sin(time * 8)
      path.move(to: CGPoint(x: -length, y: -2.8))
      path.addQuadCurve(
        to: CGPoint(x: 0.55, y: 0.14), control: CGPoint(x: -length * 0.31, y: bow - 2.6))
      path.addQuadCurve(
        to: CGPoint(x: -length, y: -2.8), control: CGPoint(x: -length * 0.29, y: bow - 5.1))
      if length > 7 {
        path.move(to: CGPoint(x: -length + 2, y: -4.35))
        path.addLine(to: CGPoint(x: -3, y: -1.86))
        path.addLine(to: CGPoint(x: -length + 1, y: -3.86))
        path.addEllipse(in: CGRect(x: -length - 1.3, y: -3.45, width: 0.95, height: 0.93))
      }
    }
    stroke.path = path
    shine.addEllipse(in: CGRect(x: -1.1, y: -0.65, width: 1.45, height: 0.85))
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
    let front = Double(pose.across(nose))
    layer.isHidden = false
    layer.opacity = Float(ease((pose.still - 0.32) / 0.61))
    layer.fillColor = Style.color(ink).withAlphaComponent(0.46).cgColor
    layer.position = CGPoint(
      x: pose.center + front + r * 0.82 + 1.3, y: floor + Double(nose.y) + r * 0.72 + 1.6)
    layer.path = CGPath(
      ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
    shine.path = CGPath(
      ellipseIn: CGRect(x: -r * 0.58, y: r * 0.17, width: r * 0.41, height: r * 0.4), transform: nil
    )
  }
}
