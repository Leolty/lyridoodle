import AppKit

/// The buttons keep native keyboard and VoiceOver behavior. Each is its
/// own specimen, so selecting a face doesn't require knowing its name.
@MainActor final class Swatch: NSButton {
  enum Kind { case face, paint, size }
  var kind: Kind = .face
  var selected = false {
    didSet {
      state = selected ? .on : .off
      needsDisplay = true
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    let accent = Style.adaptive(0x5943B0, 0xC2B2FF)
    let text = selected ? accent : Style.adaptive(0x383347, 0xF0EBFF)
    func word(_ str: String, _ font: NSFont, _ y: Double) {
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: text]
      let size = (str as NSString).size(withAttributes: attrs)
      (str as NSString).draw(
        at: CGPoint(x: bounds.midX - size.width / 2, y: y - size.height / 2), withAttributes: attrs)
    }
    func frame(_ box: NSRect, _ radius: Double) {
      let outline = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
      (isHighlighted
        ? Style.adaptive(0xDDD8FE, 0x564D71)
        : selected ? Style.adaptive(0xEEEAFF, 0x3D345C) : Style.adaptive(0xFFFFFF, 0x2B2839))
        .setFill()
      outline.fill()
      (selected ? accent : Style.adaptive(0xE4DFE0, 0x474353)).setStroke()
      outline.lineWidth = selected ? 1.65 : 1
      outline.stroke()
    }
    switch kind {
    case .face:
      frame(bounds.insetBy(dx: 1, dy: 1), 12)
      if tag == 0 {
        let symbol = NSImage(systemSymbolName: "music.note.list", accessibilityDescription: nil)!
        let image = symbol.withSymbolConfiguration(.init(pointSize: 18, weight: .semibold))!
        image.lockFocus()
        text.setFill()
        NSRect(origin: .zero, size: image.size).fill(using: .sourceAtop)
        image.unlockFocus()
        image.isTemplate = false
        image.draw(
          in: CGRect(
            x: bounds.midX - image.size.width / 2, y: 13, width: image.size.width,
            height: image.size.height), from: .zero, operation: .sourceOver, fraction: 1,
          respectFlipped: true, hints: nil)
      } else {
        word("Aa", Style(family: title, size: tag == 5 ? 19 : 22).font, 25)
      }
      word(title, .systemFont(ofSize: 11, weight: .medium), 46)
    case .size:
      frame(bounds.insetBy(dx: 1, dy: 1), 9)
      word(title, .systemFont(ofSize: Double(11 + tag), weight: .semibold), bounds.midY)
    case .paint:
      let x = bounds.midX
      let y = bounds.midY
      if selected || isHighlighted {
        let ring = NSBezierPath(ovalIn: NSRect(x: x - 17.8, y: y - 17.8, width: 35.6, height: 35.6))
        accent.setStroke()
        ring.lineWidth = 2
        ring.stroke()
      }
      let disk = NSBezierPath(ovalIn: NSRect(x: x - 14, y: y - 14, width: 28, height: 28))
      NSGraphicsContext.saveGraphicsState()
      disk.addClip()
      if tag == 0 {
        let colors = Style.colors.map { Style.color($0.1) }
        NSGradient(colors: [colors[4], colors[0], colors[3], colors[2], colors[1], colors[5]])!
          .draw(in: disk.bounds, angle: 38)
      } else {
        let tint = Style.color(Style.colors[tag - 1].1)
        NSGradient(colors: [
          tint.blended(withFraction: 0.23, of: .white)!, tint,
          tint.blended(withFraction: 0.12, of: .black)!,
        ])?.draw(in: disk.bounds, angle: 75)
        NSColor.white.withAlphaComponent(0.52).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 7.0, y: y - 9.4, width: 6.2, height: 3.3)).fill()
      }
      Style.color(0x38234A).withAlphaComponent(0.15).setStroke()
      disk.lineWidth = 1.65
      disk.stroke()
      if selected {
        let mark = NSBezierPath()
        mark.move(to: NSPoint(x: x - 5, y: y))
        mark.line(to: NSPoint(x: x - 1.6, y: y + 3.5))
        mark.line(to: NSPoint(x: x + 5.5, y: y - 4))
        mark.lineWidth = 2.3
        mark.lineCapStyle = .round
        mark.lineJoinStyle = .round
        Style.color(0x262343).setStroke()
        mark.stroke()
      }
      NSGraphicsContext.restoreGraphicsState()
    }
  }
}
