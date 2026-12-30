import AppKit

/// The wash and its solid share a hue. A slanted fill mirrors the lettering.
@MainActor final class Swatch: NSButton {
  var selected = false {
    didSet {
      state = selected ? .on : .off
      needsDisplay = true
    }
  }
  override func draw(_ dirtyRect: NSRect) {
    let n = Style.colors.count
    let x = bounds.midX
    let y = bounds.midY
    let ring = NSBezierPath(ovalIn: NSRect(x: x - 15.5, y: y - 15.5, width: 31, height: 31))
    if selected || isHighlighted {
      NSColor.labelColor.withAlphaComponent(selected ? 0.9 : 0.36).setStroke()
      ring.lineWidth = 1.6
      ring.stroke()
    }
    let disk = NSBezierPath(ovalIn: NSRect(x: x - 12.5, y: y - 12.5, width: 25, height: 25))
    let first = Style.color(Style.colors[tag % n].1)
    NSGraphicsContext.saveGraphicsState()
    disk.addClip()
    if tag < n {
      first.setFill()
      disk.fill()
    } else {
      NSGradient(starting: first, ending: Style.color(Style.washes[tag - n].2))?.draw(
        in: disk.bounds, angle: 32)
      NSColor.white.withAlphaComponent(0.62).setFill()
      NSBezierPath(ovalIn: NSRect(x: x - 6, y: y - 8, width: 6, height: 2.7)).fill()
    }
    NSColor.black.withAlphaComponent(0.13).setStroke()
    disk.lineWidth = 1.2
    disk.stroke()
    NSGraphicsContext.restoreGraphicsState()
    if selected {
      let check = NSBezierPath()
      check.move(to: CGPoint(x: x - 4.4, y: y))
      check.line(to: CGPoint(x: x - 1.2, y: y + 3))
      check.line(to: CGPoint(x: x + 4.7, y: y - 3.6))
      check.lineWidth = 2.1
      check.lineCapStyle = .round
      check.lineJoinStyle = .round
      Style.color(0x302938).setStroke()
      check.stroke()
    }
  }
}
