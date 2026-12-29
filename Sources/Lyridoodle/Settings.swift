import AppKit

@MainActor final class Settings: NSObject {
  let panel = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 502, height: 568),
    styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered,
    defer: false)
  let follow = NSSwitch()
  let status = NSTextField(labelWithString: "")
  private let paintName = NSTextField(labelWithString: "")
  private var buttons = [Swatch]()
  private let card = Twilight()
  private let faceName = NSTextField(labelWithString: "")
  private var stage: Stage?
  private var painter: Painter?
  private var style: Style
  private var animation: Timer?
  private var began = 0.0
  private var recording: Recording?
  private var sampleIndex = 0
  private var canSample: Bool {
    recording == nil && (style.automatic || style.family == "By genre")
  }
  var onStyle: ((Style) -> Void)?
  var onMusic: ((Bool) -> Void)?

  init(style: Style = .saved) {
    self.style = style
    super.init()
    panel.isReleasedWhenClosed = false
    panel.title = "Lyridoodle"
    panel.titlebarAppearsTransparent = true
    panel.titleVisibility = .hidden
    panel.backgroundColor = Style.adaptive(0xFCFAF7, 0x201E2A)
    panel.center()
    panel.setFrameAutosaveName("LyridoodleStudio")
    let body = panel.contentView!
    func add(_ control: NSView, _ x: Int, _ top: Int, _ w: Int, _ h: Int) {
      control.frame = CGRect(x: x, y: 568 - top - h, width: w, height: h)
      body.addSubview(control)
    }
    func label(_ text: String, _ x: Int, _ y: Int, _ width: Int) {
      let field = NSTextField(labelWithString: text)
      field.font = .systemFont(ofSize: 13, weight: .semibold)
      field.textColor = Style.adaptive(0x302842, 0xFFF7F0)
      add(field, x, y, width, 20)
    }
    add(card, 0, 0, 502, 179)
    card.wantsLayer = true
    card.replay = { [weak self] in
      guard let self else { return }
      if self.canSample {
        self.sampleIndex = (self.sampleIndex + 1) % Sampler.tracks.count
        self.refresh()
      } else {
        self.replay()
      }
    }
    panel.isMovableByWindowBackground = true
    let secondary = Style.adaptive(0x706880, 0xBEB7CE)
    let accent = Style.adaptive(0x6148BA, 0xCAB8FF)
    func rule(_ top: Int) {
      let rule = NSBox()
      rule.boxType = .separator
      add(rule, 25, top, 452, 1)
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
    label("Follow Apple Music", 26, 199, 247)
    status.textColor = secondary
    status.font = .systemFont(ofSize: 12)
    add(status, 26, 220, 395, 21)
    add(follow, 435, 204, 43, 26)
    follow.setAccessibilityLabel("Follow Apple Music")
    follow.target = self
    follow.action = #selector(music)
    let privacy = NSTextField(
      wrappingLabelWithString:
        "Only the title and artist go to LRCLIB. Lyridoodle searches AMLL on this Mac and fetches matching files from GitHub. Genre, duration and playback position stay on your Mac."
    )
    privacy.font = .systemFont(ofSize: 11.5)
    privacy.textColor = secondary
    add(privacy, 26, 242, 450, 48)
    rule(296)
    label("Lettering", 26, 316, 85)
    faceName.font = .systemFont(ofSize: 12)
    faceName.textColor = secondary
    add(faceName, 97, 317, 280, 20)
    let reset = NSButton(title: "Reset look", target: self, action: #selector(reset))
    reset.isBordered = false
    reset.font = .systemFont(ofSize: 12, weight: .medium)
    reset.contentTintColor = accent
    add(reset, 405, 310, 76, 26)
    choices(Style.fonts, .face, 24, 342, 77, 69, 66)
    buttons.first?.toolTip = "Match the typeface to the genre in Music. Unknown genres use Rounded."
    label("Size", 26, 432, 75)
    choices(["Small", "Medium", "Large"], .size, 131, 423, 117, 112, 35)
    rule(475)
    label("Paint", 26, 495, 70)
    paintName.font = .systemFont(ofSize: 11.5)
    paintName.textColor = secondary
    add(paintName, 26, 514, 105, 21)
    choices(["Per song"] + Style.colors.map { $0.0 }, .paint, 131, 492, 50, 45, 44)
    buttons[9].toolTip = "A repeatable color for every song"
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
    let current = recording ?? Sampler.tracks[sampleIndex]
    let sample = style.forSong(current)
    card.toolTip = canSample ? "Try another sample song" : "Replay a handoff"
    card.setAccessibilityLabel(card.toolTip)
    let genre = recording == nil ? current.genre : "By genre"
    faceName.stringValue =
      style.family == "By genre"
      ? genre + " · " + sample.family : sample.font.displayName ?? sample.family
    if style.automatic, let choice = Style.colors.first(where: { $0.1 == sample.ink }) {
      paintName.stringValue = "Per song · " + choice.0
    }
    guard let screen = panel.screen ?? NSScreen.main else { return }
    let scale = Int(screen.backingScaleFactor)
    if painter?.scale != scale { painter = try? Painter(scale: scale) }
    let dock = Dock(
      screen: screen, rect: CGRect(x: 0, y: 0, width: 502, height: 48), window: 0, magnification: 0,
      tile: 42)
    guard
      let next = try? Stage(
        dock, style: sample, phrases: Sampler.phrases(for: sample.font), renderer: painter,
        centered: true)
    else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    stage?.root.removeFromSuperlayer()
    stage = next
    next.root.frame.origin.y = 15 - Painter.baseline
    card.layer?.addSublayer(next.root)
    CATransaction.commit()
    replay()
  }

  private func replay() {
    animation?.invalidate()
    began = CACurrentMediaTime()
    animate()
    if panel.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      let timer = Timer(
        timeInterval: 1 / 30, target: self, selector: #selector(animate), userInfo: nil,
        repeats: true)
      RunLoop.main.add(timer, forMode: .common)
      animation = timer
    }
  }

  @objc private func animate() {
    guard let stage else {
      animation?.invalidate()
      return
    }
    let t = CACurrentMediaTime() - began
    let finish = stage.score.duration
    let position = 1.36 + max(0, t - 0.36)
    stage.draw(min(position, finish + 1.36), pointer: CGPoint(x: -500, y: 500))
    if position >= finish + 1.36 || !panel.isVisible { animation?.invalidate() }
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
    sampleIndex = 0
    style = Style()
    apply()
  }
}
