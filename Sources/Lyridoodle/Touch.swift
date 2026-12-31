import AppKit

/// Wet edge above the glyphs, with a taper that grows on a held note.
@MainActor final class Touch {
  let stroke = CAShapeLayer()
  private let glint = CAShapeLayer()

  private let style: Style
  init(in layer: CALayer, style: Style, scale: Int) {
    self.style = style
    stroke.contentsScale = CGFloat(scale)
    glint.contentsScale = CGFloat(scale)
    stroke.zPosition = 3
    stroke.fillColor = Style.color(style.ink).cgColor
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
    let u = style.size / 22
    let release = 1 - ease((phase - 0.78) / 0.22)
    let length = min(run / u, brush ? 36 + 35 * hold : 31 + 19 * hold) * release
    stroke.isHidden = length < 0.8
    guard !stroke.isHidden else { return }
    stroke.position = CGPoint(x: x, y: y)
    stroke.setAffineTransform(CGAffineTransform(scaleX: u, y: u))
    stroke.fillColor = Style.color(style.tint(at: (x - line.x) / max(1, line.width))).cgColor
    let path = CGMutablePath()
    let shine = CGMutablePath()
    let pressure = ease(length / 9) * (0.72 + 0.28 * sin(.pi * phase))
    func point(_ t: Double, _ h: Double) -> CGPoint { CGPoint(x: -length * t, y: h * pressure) }
    if brush {
      // Load a bead where the tuft bends. Split the heel into a fine,
      // springy bristle and a long, asymmetric sweep.
      let bow = 1.4 * hold + 0.35 * sin(phase * .pi * 2)
      path.move(to: point(1, -2.15))
      path.addCurve(
        to: point(0, 0.9), control1: point(0.71, -3.5 - bow), control2: point(0.27, -3.6 - bow))
      path.addCurve(
        to: point(1, -2.15), control1: point(0.12, -8.7 - bow), control2: point(0.67, -6.7 - bow))
      path.closeSubpath()
      path.move(to: point(0.88, -4.5))
      path.addQuadCurve(to: point(0.09, -1.65), control: point(0.30, -10.8 - bow))
      path.addQuadCurve(to: point(0.88, -4.5), control: point(0.31, -9 - bow))
      path.addEllipse(
        in: CGRect(
          x: -2.35 * pressure, y: -2.5 * pressure, width: 4.12 * pressure, height: 4.32 * pressure))
      shine.move(to: point(0.65, -3.74 - 0.68 * bow))
      shine.addQuadCurve(to: point(0.085, -1.22), control: point(0.28, -3.99 - bow))
      shine.addQuadCurve(to: point(0.65, -3.74 - 0.68 * bow), control: point(0.33, -5.8 - bow))
      // One satellite droplet falls back into the sweep.
      let bead = unit((length - 14) / 25) * sin(.pi * phase)
      path.addEllipse(
        in: CGRect(x: -length * 0.88, y: -6.4 - bow, width: 2.7 * bead, height: 1.9 * bead))
    } else {
      // Two hand-drawn passes with a dry, broken heel. Positions follow
      // the word, avoiding random noise on paused frames.
      let bow = 0.56 * sin(time * 8)
      path.move(to: point(1, -2.5))
      path.addQuadCurve(to: CGPoint(x: 0.9, y: 0.62), control: point(0.41, bow - 2.7))
      path.addQuadCurve(to: point(1, -2.5), control: point(0.25, bow - 6.4))
      path.move(to: point(0.97, -4.6))
      path.addLine(to: point(0.13, -2.2))
      path.addLine(to: point(0.79, -5.2))
      path.addLine(to: point(0.94, -5.0))
      path.closeSubpath()
      path.addEllipse(
        in: CGRect(
          x: -1.48 * pressure, y: -1.8 * pressure, width: 2.5 * pressure, height: 2.9 * pressure))
      for i in 0..<4 {
        let f = (phase * 3 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1)
        let r = pressure * (1 - f) * 1.05
        let dx = min(length, 3 + Double(i) * 2 + f * 5)
        path.addEllipse(in: CGRect(x: -dx, y: -2.8 - f * 4, width: r * 1.6, height: r))
      }
    }
    stroke.path = path
    shine.addEllipse(
      in: CGRect(x: -1.48 * pressure, y: 0, width: 1.55 * pressure, height: 0.88 * pressure))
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

/// Three small dots, in the lettering of the song. They take on the paint one
/// after the other. When the last one has it, the singing is about to start.
@MainActor final class Dots {
  let layer = CALayer()
  private let dots = (0..<3).map { _ in (paper: CAShapeLayer(), paint: CAShapeLayer()) }
  private let style: Style
  static let step = 15.0

  init(_ style: Style, scale: Int) {
    self.style = style
    let u = style.size / 22, r = 2.9 * u
    let circle = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
    for (i, dot) in dots.enumerated() {
      dot.paper.path = circle
      dot.paper.position = CGPoint(x: (Double(i) * Self.step + 4) * u, y: 5 * u)
      dot.paper.fillColor = Style.color(style.paper).cgColor
      dot.paper.strokeColor = style.edge.cgColor
      dot.paper.lineWidth = style.weight * 1.1
      dot.paper.shadowOpacity = 0.5
      dot.paper.shadowRadius = 1.3
      dot.paper.shadowOffset = CGSize(width: 0, height: -0.6)
      dot.paint.path = CGPath(
        ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r).insetBy(dx: 0.4 * u, dy: 0.4 * u),
        transform: nil)
      dot.paint.fillColor = Style.color(style.tint(at: Double(i) / 2)).cgColor
      for part in [dot.paper, dot.paint] { part.contentsScale = CGFloat(scale) }
      dot.paper.addSublayer(dot.paint)
      layer.addSublayer(dot.paper)
    }
    layer.isHidden = true
  }
  /// - Parameter middle: Center them here, instead of starting at the line.
  func show(_ rest: Plan.Rest?, _ t: Double, floor: Double, middle: Double? = nil) {
    guard let rest else {
      layer.isHidden = true
      return
    }
    let u = style.size / 22
    layer.isHidden = false
    layer.position = CGPoint(x: middle.map { $0 - (Self.step + 4) * u } ?? rest.x, y: floor + 40)
    layer.opacity = Float(0.92 * ease((t - rest.since) / 0.7) * ease((rest.until - t) / 0.4))
    let done = (t - rest.since) / max(0.1, rest.until - rest.since - 0.5) * 3
    for (i, dot) in dots.enumerated() {
      dot.paint.opacity = Float(ease(done - Double(i)))
      let breath = 1 + 0.05 * sin(t * 1.7 - Double(i) * 0.55)
      dot.paper.setAffineTransform(CGAffineTransform(scaleX: breath, y: breath))
    }
  }
}
