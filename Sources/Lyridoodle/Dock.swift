import AppKit

/// Use the Dock's actual hit region. Its window bounds can be the entire display.
/// NSWindow queries the window server without posting events or reading pixels.
@MainActor
struct Dock {
  let screen: NSScreen
  let rect: CGRect
  let window: Int
  let magnification: CGFloat
  let tile: CGFloat

  static func measure() -> Dock? {
    let windows =
      CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    let ids = Set(
      windows.compactMap { w -> Int? in
        guard w["kCGWindowOwnerName"] as? String == "Dock",
          w["kCGWindowLayer"] as? Int == Int(CGWindowLevelForKey(.dockWindow))
        else { return nil }
        return w["kCGWindowNumber"] as? Int
      })
    for screen in NSScreen.screens {
      let frame = screen.frame
      let top = screen.visibleFrame.minY
      guard top - frame.minY > 12 else { continue }
      let y = (top + frame.minY) / 2
      let id = hit(frame.midX, y)
      guard ids.contains(id) else { continue }
      let left = edge(outside: frame.minX - 1, inside: frame.midX) { hit($0, y) == id }
      let right = edge(outside: frame.maxX, inside: frame.midX) { hit($0, y) == id } + 1
      let rect = CGRect(x: left, y: frame.minY, width: right - left, height: top - frame.minY)
      let prefs = UserDefaults.standard.persistentDomain(forName: "com.apple.dock")
      let tile = prefs?["tilesize"] as? Double ?? 48
      let large = prefs?["largesize"] as? Double ?? tile
      let zoom = (prefs?["magnification"] as? Bool == true) ? max(0, large - tile) : 0
      return Dock(screen: screen, rect: rect, window: id, magnification: zoom, tile: tile)
    }
    return nil
  }

  /// Why nobody can come out with the Dock as it is set up, or nil.
  static func problem(_ prefs: [String: Any]?) -> String? {
    if let side = prefs?["orientation"] as? String, side != "bottom" {
      return "Move the Dock to the bottom of the screen"
    }
    return prefs?["autohide"] as? Bool == true ? "Turn off hiding for the Dock" : nil
  }
  static var problem: String? {
    problem(UserDefaults.standard.persistentDomain(forName: "com.apple.dock"))
  }

  func same(as other: Dock) -> Bool {
    rect == other.rect && screen == other.screen && magnification == other.magnification
      && window == other.window
  }
  /// It is still where it was measured.
  var stands: Bool {
    Self.hit(rect.minX + 1, rect.midY) == window && Self.hit(rect.minX - 2, rect.midY) != window
      && rect.maxY == screen.visibleFrame.minY
  }

  static func hit(_ x: CGFloat, _ y: CGFloat) -> Int {
    NSWindow.windowNumber(at: CGPoint(x: x, y: y), belowWindowWithWindowNumber: 0)
  }

  static func edge(outside: CGFloat, inside: CGFloat, contains: (CGFloat) -> Bool) -> CGFloat {
    var a = outside
    var b = inside
    while abs(a - b) > 1 {
      let p = floor((a + b) / 2)
      if contains(p) { b = p } else { a = p }
    }
    return b
  }
}

/// Smooth envelope through the center and shoulders of the magnified icons.
/// Fitting a curve keeps the feet from falling between adjacent icon hit regions.
struct Ridge {
  var x = 0.0, height = 0.0, tile = 38.0
  func rise(at point: Double) -> Double {
    let distance = abs(x - point) / max(tile, 1)
    return height * (1 - ease((distance - 1.05) / 3.05))
  }
}
