import AppKit

@MainActor
final class Settings: NSObject {
  private let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 464, height: 522),
    styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
  var panel: NSWindow { window }
  let fontList = NSPopUpButton()
  let pointSize = NSSlider()
  let sizeLabel = NSTextField(labelWithString: "")
  let paint = NSColorWell(), paper = NSColorWell(), border = NSColorWell()
  let weight = NSSlider(), preview = NSSlider()
  let perSong = NSButton(checkboxWithTitle: "Pick a color for each song", target: nil, action: nil)
  let follow = NSSwitch()
  let status = NSTextField(labelWithString: "")
  private var proof: Lettering?
  let card = NSView()
  let pencil = CALayer(), brush = CALayer()
  private var painter: Painter?
  private var style = Style.saved
  var onStyle: ((Style) -> Void)?
  var onMusic: ((Bool) -> Void)?
  override init() {
    super.init()
    window.title = "Lyridoodle"
    window.isReleasedWhenClosed = false
    window.center()
    window.setFrameAutosaveName("Lettering")
    let body = window.contentView!
    func add(_ control: NSView, _ x: Int, _ top: Int, _ w: Int, _ h: Int) {
      control.frame = CGRect(x: x, y: 522 - top - h, width: w, height: h)
      body.addSubview(control)
    }
    func label(_ text: String, _ x: Int, _ y: Int, _ width: Int, _ bold: Bool = false) {
      let field = NSTextField(labelWithString: text)
      field.font = .systemFont(ofSize: 13, weight: bold ? .semibold : .regular)
      add(field, x, y, width, 20)
    }
    add(card, 20, 15, 424, 107)
    card.wantsLayer = true
    card.layer?.cornerRadius = 15
    card.layer?.backgroundColor = NSColor(srgbRed: 0.21, green: 0.23, blue: 0.30, alpha: 1).cgColor
    painter = try? Painter(scale: 2)
    for (i, layer) in [pencil, brush].enumerated() {
      layer.frame = CGRect(
        x: i == 0 ? 102 : 211, y: 5, width: Painter.width, height: Painter.height)
      layer.contentsScale = 2
      card.layer?.addSublayer(layer)
    }
    label("Typeface", 24, 146, 90, true)
    add(fontList, 131, 140, 313, 28)
    fontList.addItems(withTitles: ["SF Rounded", "System"])
    fontList.menu?.addItem(.separator())
    fontList.addItems(withTitles: NSFontManager.shared.availableFontFamilies.sorted())
    label("Size", 24, 181, 90)
    add(pointSize, 135, 178, 245, 24)
    add(sizeLabel, 393, 181, 54, 22)
    pointSize.minValue = 15
    pointSize.maxValue = 34
    for (name, field, x) in [("Paint", paint, 24), ("Words", paper, 170), ("Outline", border, 311)]
    {
      label(name, x, 224, 75, true)
      field.colorWellStyle = .minimal
      add(field, x + 73, 216, 54, 30)
    }
    add(perSong, 22, 253, 310, 25)
    label("Outline width", 24, 296, 108)
    label("Read ahead", 24, 331, 108)
    add(weight, 135, 292, 306, 25)
    add(preview, 135, 327, 306, 25)
    weight.minValue = 0.7
    weight.maxValue = 2.8
    preview.minValue = 0.36
    preview.maxValue = 0.94
    let rule = NSBox()
    rule.boxType = .separator
    add(rule, 24, 367, 416, 1)
    label("Follow Apple Music", 24, 384, 195, true)
    add(follow, 400, 381, 43, 26)
    let privacy = NSTextField(
      wrappingLabelWithString:
        "LRCLIB receives the song title and artist. Lyridoodle searches the AMLL catalog on this Mac and downloads matching files from GitHub. Duration and playback position stay on this Mac."
    )
    privacy.textColor = .secondaryLabelColor
    privacy.font = .systemFont(ofSize: 12)
    add(privacy, 24, 410, 416, 57)
    status.textColor = .secondaryLabelColor
    status.font = .systemFont(ofSize: 12)
    add(status, 24, 484, 285, 22)
    let reset = NSButton(title: "Reset Look", target: self, action: #selector(reset))
    add(reset, 335, 476, 112, 32)
    for control: NSControl in [fontList, pointSize, paint, paper, border, perSong, weight, preview]
    {
      control.target = self
      control.action = #selector(change)
    }
    follow.target = self
    follow.action = #selector(music)
    populate()
  }
  func show(following: Bool, message: String) {
    follow.state = following ? .on : .off
    status.stringValue = message
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  private func populate() {
    fontList.selectItem(withTitle: style.family)
    pointSize.doubleValue = style.size
    paint.color = Style.color(style.ink)
    paper.color = Style.color(style.paper)
    border.color = Style.color(style.outline)
    perSong.state = style.automatic ? .on : .off
    weight.doubleValue = style.weight
    preview.doubleValue = style.preview
    refresh()
  }
  private func refresh() {
    sizeLabel.stringValue = "\(Int(style.size)) pt"
    let text = "A little bit of sky"
    let attrs: [NSAttributedString.Key: Any] = [.font: style.font]
    let width = ceil((text as NSString).size(withAttributes: attrs).width)
    let x = (424 - width) / 2
    let edge = x + ("A little" as NSString).size(withAttributes: attrs).width
    let row = Line(text: text, x: x, width: width, start: 0, end: 1, pass: 0, words: [], gap: 0)
    let label = Lettering(row, font: style.font, scale: 2, style: style, artist: .pencil)
    painter?.paint = Style.rgb(style.ink)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    proof?.root.removeFromSuperlayer()
    proof = label
    card.layer?.addSublayer(label.root)
    label.root.position.y = 49
    label.show(fill: edge, opacity: 1)
    pencil.position = CGPoint(x: edge - 39, y: 41)
    brush.position = CGPoint(x: min(371, x + width + 25), y: 41)
    brush.opacity = Float(style.preview + 0.06)
    painter?.render([
      (Pose(artist: .pencil, center: 0, clock: 1, travel: 0, writing: 1, stride: 0), pencil),
      (Pose(artist: .brush, center: 0, clock: 1, travel: 0, writing: 0, stride: 0), brush),
    ])
    CATransaction.commit()
  }
  @objc private func change(_ sender: NSControl) {
    if sender === paint { perSong.state = .off }
    style.family = fontList.titleOfSelectedItem ?? "SF Rounded"
    style.size = pointSize.doubleValue.rounded()
    style.ink = Style.hex(paint.color)
    style.paper = Style.hex(paper.color)
    style.outline = Style.hex(border.color)
    style.weight = weight.doubleValue
    style.preview = preview.doubleValue
    style.automatic = perSong.state == .on
    style.save()
    refresh()
    onStyle?(style)
  }
  @objc private func music() { onMusic?(follow.state == .on) }
  @objc private func reset() {
    style = Style()
    style.save()
    populate()
    onStyle?(style)
  }
}
