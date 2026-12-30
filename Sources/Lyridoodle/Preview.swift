import AppKit
import SwiftUI

/// A small Dock of its own, so a change can be judged where it will be seen.
@MainActor final class PreviewDock: NSView {
  static let size = CGSize(width: 560, height: 212)
  /// Pictures for the website leave out whoever's Dock this is.
  static var plain = false

  private static let floor = CGRect(x: 30, y: 24, width: 500, height: 52)
  private let sky = CAGradientLayer(), first = CAGradientLayer(), second = CAGradientLayer()
  private let glass = CALayer(), shelf = CALayer()
  private let ticker = Ticker()
  private var painter: Painter?
  private(set) var stage: Stage?
  private var began = 0.0
  private var style = Style()
  private var turn = 0
  /// The background can be switched without changing the Mac.
  var dark = false { didSet { if dark != oldValue { paint() } } }

  private static let songs: [[Phrase]] = [
    [
      Phrase("I kept the rain in a cup", [0.24, 0.5, 0.2, 0.62, 0.22, 0.2, 0.9]),
      Phrase("and drew you a cloud", [0.3, 0.46, 0.4, 0.2, 1.1]),
      Phrase("The moon fell in my shoe", [0.2, 0.62, 0.44, 0.24, 0.26, 0.95]),
      Phrase("so I walked it home", [0.3, 0.24, 0.62, 0.3, 1.2]),
    ],
    [
      Phrase("Nine little boats of paper", [0.42, 0.5, 0.62, 0.24, 1.0]),
      Phrase("asleep on the kitchen floor", [0.7, 0.24, 0.2, 0.55, 0.95]),
      Phrase("Somebody painted the sea", [0.8, 0.7, 0.24, 1.2]),
      Phrase("right under the door", [0.42, 0.55, 0.22, 1.1]),
    ],
  ]
  private static let short = [
    Phrase("A moonlit paw", [0.4, 1.1, 1.1]), Phrase("a silver tail", [0.36, 1.0, 1.2]),
    Phrase("a cup of rain", [0.36, 0.5, 0.24, 1.2]), Phrase("a paper sea", [0.36, 0.9, 1.3]),
  ]

  init() {
    super.init(frame: CGRect(origin: .zero, size: Self.size))
    wantsLayer = true
    layer?.masksToBounds = true
    for wash in [first, second] {
      wash.type = .radial
      wash.startPoint = CGPoint(x: 0.5, y: 0.5)
      wash.endPoint = CGPoint(x: 1, y: 1)
    }
    sky.frame = bounds
    first.frame = CGRect(x: -120, y: 10, width: 460, height: 330)
    second.frame = CGRect(x: 250, y: -40, width: 480, height: 340)
    glass.frame = Self.floor
    glass.cornerRadius = 17
    glass.cornerCurve = .continuous
    glass.borderWidth = 1
    glass.shadowOpacity = 0.22
    glass.shadowRadius = 9
    glass.shadowOffset = CGSize(width: 0, height: -3)
    glass.shadowPath = CGPath(
      roundedRect: glass.bounds, cornerWidth: 17, cornerHeight: 17, transform: nil)
    shelf.frame = Self.floor
    layer?.sublayers = [sky, first, second, glass, shelf]
    fill()
    ticker.tick = { [weak self] in self?.frame($0) }
    setAccessibilityElement(true)
    setAccessibilityRole(.image)
    setAccessibilityLabel("The animals writing a line on a small Dock, with the chosen look")
    toolTip = "Click for other words"
  }
  required init?(coder: NSCoder) { nil }

  // MARK: The Dock

  /// Your own apps, in your own order. Only their icons are read.
  private static func apps() -> [String] {
    let usual = [
      "/System/Applications/Apps.app", "/Applications/Safari.app",
      "/System/Applications/Messages.app", "/System/Applications/Mail.app",
      "/System/Applications/Maps.app", "/System/Applications/Photos.app",
      "/System/Applications/Calendar.app", "/System/Applications/Notes.app",
      "/System/Applications/Music.app", "/System/Applications/Podcasts.app",
    ]
    let tiles =
      plain
      ? nil
      : UserDefaults.standard.persistentDomain(forName: "com.apple.dock")?["persistent-apps"]
        as? [[String: Any]]
    let mine = (tiles ?? []).compactMap { tile -> String? in
      let data = (tile["tile-data"] as? [String: Any])?["file-data"] as? [String: Any]
      return (data?["_CFURLString"] as? String).flatMap { URL(string: $0)?.path(percentEncoded: false) }
    }
    let there = { (path: String) in FileManager.default.fileExists(atPath: path) }
    let chosen = mine.filter(there)
    return Array((chosen.count >= 5 ? chosen : usual.filter(there)).prefix(9))
  }
  private func fill() {
    let paths = ["/System/Library/CoreServices/Finder.app"] + Self.apps()
    let size = 39.0
    let room = Self.floor.width - 20
    let step = (room - size) / Double(max(1, paths.count))
    let scale = NSScreen.main?.backingScaleFactor ?? 2
    func add(_ image: NSImage, _ x: Double) {
      let icon = CALayer()
      icon.frame = CGRect(x: x, y: (Self.floor.height - size) / 2, width: size, height: size)
      icon.contentsScale = scale
      icon.contentsGravity = .resizeAspect
      var box = CGRect(x: 0, y: 0, width: size * scale, height: size * scale)
      icon.contents = image.cgImage(forProposedRect: &box, context: nil, hints: nil)
      shelf.addSublayer(icon)
    }
    for (i, path) in paths.enumerated() {
      add(NSWorkspace.shared.icon(
          forFile: URL(fileURLWithPath: path).resolvingSymlinksInPath().path), 10 + Double(i) * step)
    }
    if let trash = NSImage(named: NSImage.trashEmptyName) { add(trash, Self.floor.width - 10 - size) }
  }

  private func paint() {
    CATransaction.begin()
    CATransaction.setAnimationDuration(0.35)
    sky.colors = (dark ? [0x23232F, 0x34333F] : [0xE6E1E6, 0xF8F4EE]).map { Style.color($0).cgColor }
    for (wash, ink) in [(first, style.ink), (second, style.paintEnd)] {
      let color = Style.color(ink)
      wash.colors = [
        color.withAlphaComponent(dark ? 0.26 : 0.34).cgColor, color.withAlphaComponent(0).cgColor,
      ]
    }
    glass.backgroundColor = CGColor(gray: 1, alpha: dark ? 0.13 : 0.46)
    glass.borderColor = CGColor(gray: 1, alpha: dark ? 0.2 : 0.75)
    glass.shadowColor = Style.color(dark ? 0x000000 : 0x51485C).cgColor
    CATransaction.commit()
  }

  // MARK: The performance

  func show(_ style: Style) {
    guard style != self.style || stage == nil else { return }
    self.style = style
    paint()
    perform()
  }
  func perform(at begin: Double = 0) {
    guard let screen = window?.screen ?? NSScreen.main else { return }
    let scale = Int(screen.backingScaleFactor)
    if painter?.scale != scale { painter = try? Painter(scale: scale) }
    let room = Self.floor.width - Score.inset - Score.margin
    let font = style.font
    var phrases = Self.songs[turn % Self.songs.count]
    if phrases.contains(where: {
      ($0.words.joined(separator: " ") as NSString).size(withAttributes: [.font: font]).width > room
    }) {
      phrases = Self.short
    }
    let sheet = Sheet(
      rows: Phrase.rows(Array(repeatElement(phrases, count: 6).joined()), from: 0.7, breath: 0.8),
      source: "Preview")
    let dock = Dock(
      screen: screen, rect: CGRect(origin: .zero, size: Self.floor.size), window: 0,
      magnification: 0, tile: 42)
    guard let next = try? Stage(dock, sheet: sheet, style: style, renderer: painter, centered: true)
    else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    stage?.root.removeFromSuperlayer()
    stage = next
    next.root.position = CGPoint(x: Self.floor.minX, y: Self.floor.maxY - Painter.baseline)
    layer?.addSublayer(next.root)
    CATransaction.commit()
    began = CACurrentMediaTime() - begin
    let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    next.draw(still ? 2.4 : begin, pointer: CGPoint(x: -500, y: 500))
    if !still && window != nil { ticker.run(60, in: self) }
  }
  private func frame(_ time: Double) {
    guard let stage, let window, window.occlusionState.contains(.visible) else { return }
    stage.draw(time - began, pointer: CGPoint(x: -500, y: 500))
    ticker.run(stage.tempo.rawValue, in: self)
    if time - began > (stage.score?.lines.last?.end ?? 0) + 30 { ticker.stop() }
  }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil { ticker.stop() } else if stage != nil { perform() }
  }
  override var mouseDownCanMoveWindow: Bool { false }
  override func mouseDown(with event: NSEvent) {
    turn += 1
    perform()
  }
}

struct PreviewView: NSViewRepresentable {
  var style: Style
  var dark: Bool
  func makeNSView(context: Context) -> PreviewDock {
    let view = PreviewDock()
    view.dark = dark
    view.show(style)
    return view
  }
  func updateNSView(_ view: PreviewDock, context: Context) {
    view.dark = dark
    view.show(style)
  }
}
