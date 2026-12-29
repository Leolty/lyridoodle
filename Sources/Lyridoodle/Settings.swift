import AppKit

@MainActor final class Settings: NSObject {
  let panel = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 486, height: 551),
    styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered,
    defer: false)
  let follow = NSSwitch()
  let status = NSTextField(labelWithString: "")
  private let paintName = NSTextField(labelWithString: "")
  private var buttons = [Swatch]()
  private var proof: Lettering?
  private let card = NSView()
  private let pencil = CALayer(), brush = CALayer()
  private var stroke: Touch?
  private let painter = try? Painter(scale: 2)
  private var style = Style.saved
  private var animation: Timer?
  private var began = 0.0
  private var recording: Recording?
  var onStyle: ((Style) -> Void)?
  var onMusic: ((Bool) -> Void)?

  override init() {
    super.init()
    panel.isReleasedWhenClosed = false
    panel.title = "Lyridoodle"
    panel.titlebarAppearsTransparent = true
    panel.titleVisibility = .hidden
    panel.appearance = NSAppearance(named: .aqua)
    panel.backgroundColor = Style.color(0xFBF9F6)
    panel.center()
    panel.setFrameAutosaveName("LyridoodleStudio")
    let body = panel.contentView!
    func add(_ control: NSView, _ x: Int, _ top: Int, _ w: Int, _ h: Int) {
      control.frame = CGRect(x: x, y: 551 - top - h, width: w, height: h)
      body.addSubview(control)
    }
    func label(_ text: String, _ x: Int, _ y: Int, _ width: Int) {
      let field = NSTextField(labelWithString: text)
      field.font = .systemFont(ofSize: 13, weight: .semibold)
      field.textColor = Style.color(0x2B263D)
      add(field, x, y, width, 20)
    }
    let heading = NSTextField(labelWithString: "Lyridoodle")
    heading.alignment = .center
    heading.font = Style(family: "Rounded", size: 16).font
    heading.textColor = Style.color(0x302948)
    add(heading, 163, 12, 160, 23)
    add(card, 22, 46, 442, 123)
    card.wantsLayer = true
    let sky = CAGradientLayer()
    sky.frame = card.bounds
    sky.colors = [0xFBBE9F, 0x997ACA, 0x383566, 0x242643].map { Style.color($0).cgColor }
    sky.locations = [0, 0.29, 0.76, 1]
    sky.startPoint = CGPoint(x: 0.48, y: 0)
    sky.endPoint = CGPoint(x: 0.53, y: 1)
    card.layer?.cornerRadius = 17
    card.layer?.masksToBounds = true
    card.layer?.addSublayer(sky)
    let night = CAShapeLayer()
    let dots = CGMutablePath()
    for i in 0..<56 {
      let x = Double((i * 137 + 19) % 442)
      let y = Double((i * i * 47 + 35) % 111 + 10)
      if x > 82 && x < 360 && y < 96 { continue }
      let radius = i % 5 == 0 ? 0.97 : 0.53
      dots.addEllipse(in: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
    }
    for (x, y) in [(55.0, 72.0), (358.0, 99.0), (390.0, 57.0), (123.0, 104.0)] {
      dots.move(to: CGPoint(x: x, y: y + 4))
      for (dx, dy) in [(1.0, 1.0), (3, 0), (1, -1), (0, -4), (-1, -1), (-3, 0), (-1, 1)] {
        dots.addLine(to: CGPoint(x: x + dx, y: y + dy))
      }
      dots.closeSubpath()
    }
    night.fillColor = Style.color(0xFFEDCF).cgColor
    night.path = dots
    sky.addSublayer(night)
    let shelf = CALayer()
    shelf.frame = CGRect(x: 0, y: 0, width: 442, height: 15)
    shelf.backgroundColor = Style.color(0x252445).withAlphaComponent(0.68).cgColor
    sky.addSublayer(shelf)
    for layer in [pencil, brush] {
      layer.contentsScale = 2
      layer.bounds.size = CGSize(width: Painter.width, height: Painter.height)
      layer.anchorPoint = CGPoint(x: 0.5, y: Painter.baseline / Double(Painter.height))
      layer.zPosition = 1
      card.layer?.addSublayer(layer)
    }
    func choices(
      _ titles: [String], _ kind: Swatch.Kind, _ x: Int, _ y: Int, _ span: Int, _ w: Int, _ h: Int
    ) {
      for (i, title) in titles.enumerated() {
        let button = Swatch()
        button.kind = kind
        button.tag = i
        button.isBordered = false
        button.title = title
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.target = self
        button.action = #selector(change)
        buttons.append(button)
        add(button, x + i * span, y, w, h)
      }
    }
    label("Lettering", 24, 187, 100)
    let reset = NSButton(title: "Reset look", target: self, action: #selector(reset))
    reset.isBordered = false
    reset.font = .systemFont(ofSize: 12, weight: .medium)
    reset.contentTintColor = Style.color(0x5642A8)
    add(reset, 389, 181, 78, 26)
    choices(Style.fonts, .face, 22, 211, 75, 67, 63)
    buttons.first?.toolTip = "Match the lettering to the song’s genre. Unlisted genres use Rounded."
    label("Size", 24, 296, 93)
    choices(["Small", "Medium", "Large"], .size, 130, 286, 113, 108, 34)
    label("Paint", 24, 344, 88)
    paintName.font = .systemFont(ofSize: 11)
    paintName.textColor = Style.color(0x605972)
    add(paintName, 24, 362, 103, 17)
    choices(["Per song"] + Style.colors.map { $0.0 }, .paint, 128, 337, 49, 43, 43)
    let rule = NSBox()
    rule.boxType = .separator
    add(rule, 24, 398, 438, 1)
    label("Follow Apple Music", 24, 421, 233)
    add(follow, 420, 414, 43, 26)
    follow.setAccessibilityLabel("Follow Apple Music")
    follow.target = self
    follow.action = #selector(music)
    status.textColor = Style.color(0x655C78)
    status.font = .systemFont(ofSize: 12)
    add(status, 24, 444, 438, 22)
    let privacy = NSTextField(
      wrappingLabelWithString:
        "Only the song title and artist go to LRCLIB. Lyridoodle matches the AMLL catalog on this Mac and fetches lyric files from GitHub. Genre, duration and playback position stay on your Mac."
    )
    privacy.font = .systemFont(ofSize: 12)
    privacy.textColor = Style.color(0x655E71)
    add(privacy, 24, 476, 438, 63)
    refresh()
  }

  func show(following: Bool, message: String, recording: Recording?) {
    self.recording = recording
    follow.state = following ? .on : .off
    status.stringValue = message
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
    refresh()
  }

  func nowPlaying(_ recording: Recording?) {
    guard panel.isVisible, self.recording != recording else { return }
    self.recording = recording
    refresh()
  }

  private func refresh() {
    for button in buttons {
      switch button.kind {
      case .face: button.selected = button.title == style.family
      case .size: button.selected = Style.sizes[button.tag] == style.size
      case .paint:
        button.selected =
          button.tag == 0
          ? style.automatic : (!style.automatic && Style.colors[button.tag - 1].1 == style.ink)
        if button.selected { paintName.stringValue = button.title }
      }
    }
    let sample = style.forSong(recording)
    let text = "A moon inside my shoe"
    let attrs: [NSAttributedString.Key: Any] = [.font: sample.font]
    let width = ceil((text as NSString).size(withAttributes: attrs).width)
    let row = Line(
      text: text, x: (442 - width) / 2, width: width, start: 0, end: 1, pass: 0, words: [], gap: 0)
    painter?.paint = Style.rgb(sample.ink)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    proof?.root.removeFromSuperlayer()
    stroke?.stroke.removeFromSuperlayer()
    let label = Lettering(row, font: sample.font, scale: 2, style: sample, artist: .pencil)
    proof = label
    card.layer?.addSublayer(label.root)
    label.root.position.y = 42
    stroke = Touch(in: card.layer!, ink: sample.ink)
    CATransaction.commit()
    animation?.invalidate()
    began = CACurrentMediaTime()
    animate()
    if panel.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      animation = Timer.scheduledTimer(
        timeInterval: 1 / 30, target: self, selector: #selector(animate), userInfo: nil,
        repeats: true)
    }
  }
  @objc private func animate() {
    guard let proof else { return }
    let t = CACurrentMediaTime() - began
    let u = ease((t - 0.22) / 1.95)
    let edge = proof.line.x + proof.line.width * (0.49 + 0.43 * u)
    let dog = Pose(artist: .pencil, center: edge - 39, clock: t, travel: edge, stride: sin(.pi * u))
    let fox = Pose(
      artist: .brush, center: min(400, proof.line.right + 35), clock: t, travel: 0, writing: 0,
      stride: 0)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    proof.show(fill: edge, opacity: 1)
    pencil.position = CGPoint(x: dog.center, y: 15)
    brush.position = CGPoint(x: fox.center, y: 15)
    stroke?.draw(x: edge, y: 55, artist: .pencil, time: t, hold: 0, room: 30)
    painter?.render([(dog, pencil), (fox, brush)])
    CATransaction.commit()
    if t > 2.66 || !panel.isVisible { animation?.invalidate() }
  }

  @objc private func change(_ button: Swatch) {
    switch button.kind {
    case .face: style.family = button.title
    case .size: style.size = Style.sizes[button.tag]
    case .paint:
      style.automatic = button.tag == 0
      if !style.automatic { style.ink = Style.colors[button.tag - 1].1 }
    }
    apply()
  }
  private func apply() {
    style.save()
    refresh()
    onStyle?(style)
  }
  @objc private func music() { onMusic?(follow.state == .on) }
  @objc private func reset() {
    style = Style()
    apply()
  }
}
