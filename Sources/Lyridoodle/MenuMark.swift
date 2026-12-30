import AppKit

@MainActor enum MenuMark {
  /// A pencil dachshund in profile, cut out of a single template silhouette.
  static func image() -> NSImage {
    let mark = NSImage(size: NSSize(width: 23, height: 18), flipped: false) { _ in
      NSColor.black.setFill()
      let p = NSBezierPath()
      p.move(to: .init(x: 0.6, y: 10))
      p.line(to: .init(x: 2, y: 13.5))
      p.line(to: .init(x: 4.9, y: 12.4))
      p.line(to: .init(x: 4, y: 9.9))
      p.curve(
        to: .init(x: 14, y: 11.8), controlPoint1: .init(x: 7, y: 10.8),
        controlPoint2: .init(x: 11, y: 9.8))
      p.curve(
        to: .init(x: 20, y: 14.4), controlPoint1: .init(x: 15, y: 15.1),
        controlPoint2: .init(x: 18, y: 16))
      p.line(to: .init(x: 22.7, y: 12.8))
      p.line(to: .init(x: 21, y: 10.9))
      p.line(to: .init(x: 18.8, y: 10.1))
      p.line(to: .init(x: 16.8, y: 4.6))
      p.line(to: .init(x: 17.8, y: 4.4))
      p.line(to: .init(x: 17.8, y: 3.1))
      p.line(to: .init(x: 14.4, y: 3.1))
      p.line(to: .init(x: 14, y: 5.8))
      p.line(to: .init(x: 6.4, y: 5.8))
      p.line(to: .init(x: 5.7, y: 4.55))
      p.line(to: .init(x: 6.5, y: 4.3))
      p.line(to: .init(x: 6.5, y: 3.1))
      p.line(to: .init(x: 3.3, y: 3.1))
      p.line(to: .init(x: 3, y: 9.3))
      p.close()
      p.appendOval(in: NSRect(x: 17.6, y: 12.3, width: 1.55, height: 1.55))
      p.appendOval(in: NSRect(x: 14.3, y: 8.7, width: 1.8, height: 4.2))
      p.windingRule = .evenOdd
      p.fill()
      return true
    }
    mark.isTemplate = true
    mark.accessibilityDescription = "Lyridoodle"
    return mark
  }
}
