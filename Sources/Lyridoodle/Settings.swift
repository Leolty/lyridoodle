import AppKit

@MainActor final class Settings: NSObject {
  let panel = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 526, height: 606),
    styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered,
    defer: false)
  let follow = NSSwitch()
  let status = NSTextField(labelWithString: "")
  private let card = Preview()
  private let faceName = NSTextField(labelWithString: "")
  private let paintName = NSTextField(labelWithString: "")
  private let face = NSPopUpButton()
  private let sizes = NSSegmentedControl()
  private let paints = NSSegmentedControl()
  private let timeLabel = NSTextField(labelWithString: "")
  private let delay = NSSlider()
  private let source = NSButton()
  private let background = NSButton()
  private var swatches = [Swatch]()
  private var genrePanel: NSWindow?
  private var stage: Stage?
  private var painter: Painter?
  private var style: Style
  private var animation: Timer?
  private var began = 0.0
  private var recording: Recording?
  private var cover: Pigment?
  private var sampleIndex = 0
  private var canSample: Bool {
    recording == nil && (style.automatic || style.family == "By genre")
  }
  var onStyle: ((Style) -> Void)?
  var onMusic: ((Bool) -> Void)?
  var onTiming: (() -> Void)?
  var onSource: (() -> Void)?

  init(style: Style = .saved) {
    self.style = style
    super.init()
    panel.isReleasedWhenClosed = false
    panel.title = "Lyridoodle"
    panel.titlebarAppearsTransparent = true
    panel.titleVisibility = .hidden
    panel.backgroundColor = Style.adaptive(0xFBFAF8, 0x242428)
    panel.center()
    panel.setFrameAutosaveName("LyridoodleStudio")
    panel.isMovableByWindowBackground = true
    let body = panel.contentView!
    func add(_ view: NSView, _ x: Int, _ y: Int, _ w: Int, _ h: Int) {
      view.frame = CGRect(x: x, y: 606 - y - h, width: w, height: h)
      body.addSubview(view)
    }
    func label(_ title: String, _ y: Int) {
      let view = NSTextField(labelWithString: title)
      view.font = .systemFont(ofSize: 13, weight: .semibold)
      add(view, 26, y, 156, 20)
    }
    func detail(_ view: NSTextField, _ x: Int, _ y: Int, _ width: Int) {
      view.font = .systemFont(ofSize: 11.5)
      view.textColor = .secondaryLabelColor
      view.lineBreakMode = .byTruncatingTail
      add(view, x, y, width, 18)
    }
    func separator(_ y: Int) {
      let rule = NSBox()
      rule.boxType = .separator
      add(rule, 26, y, 474, 1)
    }
    func link(_ title: String, _ x: Int, _ y: Int, _ width: Int, _ action: Selector) {
      let b = NSButton(title: title, target: self, action: action)
      b.isBordered = false
      b.font = .systemFont(ofSize: 12, weight: .medium)
      b.contentTintColor = Style.adaptive(0x4363AA, 0xACC7FF)
      add(b, x, y, width, 24)
    }
    func segments(_ view: NSSegmentedControl, _ titles: [String], _ y: Int) {
      view.segmentCount = titles.count
      view.trackingMode = .selectOne
      view.segmentStyle = .rounded
      for (i, title) in titles.enumerated() {
        view.setLabel(title, forSegment: i)
        view.setWidth(98, forSegment: i)
      }
      view.target = self
      view.action = #selector(selectSegment)
      add(view, 184, y, 318, 28)
    }
    add(card, 0, 0, 526, 143)
    card.wantsLayer = true
    card.layer?.masksToBounds = true
    card.replay = { [weak self] in self?.nextSong() }
    for (i, button) in [background, NSButton()].enumerated() {
      let hint = i == 0 ? "Switch preview background" : "Replay the preview"
      button.isBordered = false
      button.image = NSImage(
        systemSymbolName: i == 0 ? "circle.lefthalf.filled" : "arrow.clockwise",
        accessibilityDescription: hint)
      button.imagePosition = .imageOnly
      button.toolTip = hint
      button.target = self
      button.action = i == 0 ? #selector(light) : #selector(replay)
      add(button, 456 + i * 28, 9, 26, 25)
    }
    label("Follow Apple Music", 163)
    detail(status, 26, 183, 420)
    add(follow, 458, 166, 42, 26)
    follow.setAccessibilityLabel("Follow Apple Music")
    follow.target = self
    follow.action = #selector(music)
    separator(212)
    label("Lettering", 232)
    detail(faceName, 26, 252, 465)
    face.setAccessibilityLabel("Lettering")
    populate(face, all: true)
    face.target = self
    face.action = #selector(chooseFont)
    add(face, 184, 223, 206, 29)
    link("Edit genres…", 399, 225, 101, #selector(editGenres))
    label("Size", 286)
    segments(sizes, ["Small", "Medium", "Large"], 278)
    sizes.setAccessibilityLabel("Lyric size")
    separator(321)
    label("Paint", 344)
    segments(paints, ["Per song", "Album", "Favorite"], 336)
    paints.setAccessibilityLabel("Paint selection")
    paints.setToolTip(
      "Use embedded art in local songs. Other songs use their usual palette.", forSegment: 1)
    detail(paintName, 26, 365, 470)
    for (i, title) in (Style.colors.map { $0.0 } + Style.washes.map { $0.0 }).enumerated() {
      let button = Swatch()
      button.tag = i
      button.isBordered = false
      button.title = title
      button.toolTip = title + (i >= 6 ? " · wash" : " · solid")
      button.setAccessibilityLabel(button.toolTip)
      button.target = self
      button.action = #selector(change)
      swatches.append(button)
      add(button, 23 + i * 39 + (i >= 6 ? 12 : 0), 387, 36, 36)
    }
    separator(436)
    label("Lyric timing", 457)
    detail(timeLabel, 26, 476, 146)
    delay.minValue = -2000
    delay.maxValue = 2000
    delay.integerValue = UserDefaults.standard.integer(forKey: "DelayMS")
    delay.target = self
    delay.action = #selector(changeTime)
    delay.isContinuous = false
    delay.setAccessibilityLabel("Lyric delay in milliseconds")
    delay.toolTip = "Drag left for earlier lyrics, right for later. Changes apply on release."
    add(delay, 185, 455, 245, 23)
    link("Reset", 444, 453, 56, #selector(zero))
    detail(NSTextField(labelWithString: "Earlier"), 186, 477, 60)
    detail(NSTextField(labelWithString: "Later"), 397, 477, 48)
    updateTime()
    separator(505)
    source.setButtonType(.switch)
    source.title = "Try LyricsDB when word timing is missing"
    source.font = .systemFont(ofSize: 12, weight: .medium)
    source.state = UserDefaults.standard.bool(forKey: "ExtraLyrics") ? .on : .off
    source.target = self
    source.action = #selector(extra)
    add(source, 24, 517, 363, 22)
    link("Reset look", 414, 516, 88, #selector(reset))
    let privacy = NSTextField(
      wrappingLabelWithString:
        "Only title and artist go to LRCLIB and, if enabled, LyricsDB. AMLL matches locally and loads files from GitHub. Artwork and timing stay on your Mac."
    )
    privacy.font = .systemFont(ofSize: 11.5)
    privacy.textColor = .secondaryLabelColor
    add(privacy, 26, 544, 470, 54)
    refresh()
  }

  private func populate(_ popup: NSPopUpButton, all: Bool) {
    for name in Style.fonts where all || name != "By genre" {
      popup.addItem(withTitle: name)
      if name != "By genre" {
        popup.lastItem?.attributedTitle = NSAttributedString(
          string: name, attributes: [.font: Style(family: name, size: 14).font])
      }
    }
  }
  @objc private func editGenres() {
    let h = 100 + Style.genres.count * 32
    let sheet = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 386, height: h), styleMask: [.titled],
      backing: .buffered, defer: false)
    sheet.title = "Lettering by genre"
    let view = sheet.contentView!
    for (i, group) in Style.genres.enumerated() {
      let y = h - 44 - i * 32
      let label = NSTextField(labelWithString: group.name)
      label.frame = CGRect(x: 27, y: y + 3, width: 116, height: 20)
      let select = NSPopUpButton()
      populate(select, all: false)
      select.selectItem(withTitle: style.mapped(i))
      select.tag = i
      select.target = self
      select.action = #selector(assignment)
      select.setAccessibilityLabel(group.name)
      select.frame = CGRect(x: 144, y: y, width: 216, height: 27)
      view.addSubview(label)
      view.addSubview(select)
    }
    let apply = NSButton(title: "Done", target: self, action: #selector(done))
    apply.keyEquivalent = "\r"
    apply.frame = CGRect(x: 261, y: 16, width: 100, height: 30)
    view.addSubview(apply)
    let restore = NSButton(title: "Restore Defaults", target: self, action: #selector(resetGenres))
    restore.frame = CGRect(x: 19, y: 16, width: 151, height: 30)
    view.addSubview(restore)
    genrePanel = sheet
    panel.beginSheet(sheet)
  }
  @objc private func resetGenres() {
    style.assignments = nil
    style.family = "By genre"
    for case let popup as NSPopUpButton in genrePanel?.contentView?.subviews ?? [] {
      popup.selectItem(withTitle: style.mapped(popup.tag))
    }
    apply()
  }
  @objc private func done() {
    if let genrePanel { panel.endSheet(genrePanel) }
    genrePanel = nil
  }
  @objc private func assignment(_ popup: NSPopUpButton) {
    var map = style.assignments ?? [:]
    map[Style.genres[popup.tag].name] = popup.titleOfSelectedItem
    style.assignments = map
    style.family = "By genre"
    apply()
  }
  @objc private func chooseFont() {
    style.family = face.titleOfSelectedItem ?? "By genre"
    apply()
  }
  @objc private func selectSegment(_ sender: NSSegmentedControl) {
    guard sender.selectedSegment >= 0 else { return }
    if sender === sizes {
      style.size = Style.sizes[sender.selectedSegment]
    } else {
      style.automatic = sender.selectedSegment != 2
      style.album = sender.selectedSegment == 1
    }
    apply()
  }
  @objc private func light() {
    card.dark = !card.isDark
    for case let b as NSButton in panel.contentView!.subviews where b.image != nil {
      b.contentTintColor = card.isDark ? .white : .darkGray
    }
  }
  func focusTiming() {
    panel.makeFirstResponder(delay)
    NSAccessibility.post(element: delay, notification: .focusedUIElementChanged)
  }
  private func updateTime() {
    let ms = Int((delay.doubleValue / 50).rounded()) * 50
    timeLabel.stringValue =
      ms == 0 ? "No adjustment" : "\(abs(ms)) ms " + (ms < 0 ? "earlier" : "later")
  }
  @objc private func zero() {
    delay.integerValue = 0
    changeTime()
  }
  @objc private func changeTime() {
    updateTime()
    let ms = Int((delay.doubleValue / 50).rounded()) * 50
    delay.integerValue = ms
    UserDefaults.standard.set(ms, forKey: "DelayMS")
    onTiming?()
  }
  @objc private func extra() {
    UserDefaults.standard.set(source.state == .on, forKey: "ExtraLyrics")
    onSource?()
  }
  @objc private func nextSong() {
    if canSample {
      sampleIndex = (sampleIndex + 1) % Sampler.tracks.count
      refresh()
    } else {
      replay()
    }
  }
  func show(following: Bool, message: String, recording: Recording?, cover: Pigment? = nil) {
    self.cover = cover
    self.recording = recording
    follow.state = following ? .on : .off
    status.stringValue = message
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
    refresh()
  }

  func nowPlaying(_ recording: Recording?, cover: Pigment? = nil) {
    guard panel.isVisible, self.recording != recording || self.cover != cover else { return }
    self.cover = cover
    self.recording = recording
    refresh()
  }

  private func refresh() {
    let current = recording ?? Sampler.tracks[sampleIndex]
    let sample = style.forSong(current, cover: cover)
    card.toolTip = canSample ? "Try another sample song" : "Replay a handoff"
    card.setAccessibilityLabel(card.toolTip)
    face.selectItem(withTitle: style.family)
    sizes.selectedSegment = Style.sizes.firstIndex(of: style.size) ?? 1
    paints.selectedSegment = style.useArtwork ? 1 : style.automatic ? 0 : 2
    for b in swatches {
      b.selected =
        !style.automatic
        && (style.wash.map { b.tag == $0 + Style.colors.count }
          ?? (b.tag < Style.colors.count && Style.colors[b.tag].1 == style.ink))
    }
    let group = Style.genres[Style.group(current.genre)].name
    let desc =
      sample.family == "Rounded"
      ? "SF Rounded"
      : sample.family == "Classic" ? "SF Pro" : sample.font.displayName ?? sample.family
    faceName.stringValue =
      (style.family == "By genre" ? group + " · " + sample.family + " · " : "") + desc + " · "
      + String(format: "%g pt", sample.font.pointSize)
    let paint =
      Style.washes.first(where: { $0.1 == sample.ink && $0.2 == sample.paintEnd })?.0 ?? Style
      .colors.first(where: { $0.1 == sample.ink })?.0 ?? "Custom"
    paintName.stringValue =
      style.useArtwork
      ? (cover == nil ? "No local cover · " + paint : "From local album artwork")
      : paint + (sample.endInk == nil ? " · solid" : " · wash")
    guard let screen = panel.screen ?? NSScreen.main else { return }
    let scale = Int(screen.backingScaleFactor)
    if painter?.scale != scale { painter = try? Painter(scale: scale) }
    let dock = Dock(
      screen: screen, rect: CGRect(x: 0, y: 0, width: 526, height: 48), window: 0, magnification: 0,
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
    next.root.frame.origin.y = 17 - Painter.baseline
    card.layer?.addSublayer(next.root)
    CATransaction.commit()
    replay()
  }

  @objc private func replay() {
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
    let n = Style.colors.count
    style.automatic = false
    style.album = false
    style.wash = button.tag >= n ? button.tag - n : nil
    style.ink = Style.colors[button.tag % n].1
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
