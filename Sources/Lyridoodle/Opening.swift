import AppKit
import CoreText

/// The name of the song, before the first word.
///
/// The title is the first thing he writes. The artist signs beside it. Then he
/// rubs it all out on his way back, and is on the mark when the singing starts.
/// A long intro gives him time to enjoy it. A short one ends with a hop.
struct Opening {
  /// How this song begins.
  enum Billing {
    /// There is time for all of it.
    case stage(Opening)
    /// They are singing already, or about to. A small credit on the right.
    case corner(since: Double)
  }
  /// What is known about the singing.
  enum Voice: Equatable {
    case unknown
    /// The first word, and when we found out.
    case at(Double, known: Double)
    /// There are no timed lyrics.
    case none(known: Double)
  }

  static let entering = 0.85, corner = 5.5
  let began: Double
  let title: Line
  let wrote: Double
  let trip: Trip
  private let mark: Double

  /// He is on the mark, or gone.
  var ready: Double { trip.arrive }
  /// The first line can appear.
  var clear: Double { trip.clears(title.x) + 0.12 }

  static func writing(_ title: String) -> Double {
    min(2.2, max(0.95, Double(title.count) * 0.085))
  }

  static func plan(title: Line, began: Double, voice: Voice, room: Double) -> Billing {
    let wrote = title.end
    let mark = title.x - Pose.nib(.pencil)
    func act(_ leave: Double, spot: Double, next: Double = .infinity, exits: Bool = false)
      -> Opening
    {
      Opening(
        began: began, title: title, wrote: wrote,
        trip: Trip(
          .pencil, from: title.right, leave: leave, spot: spot, mark: mark, next: next, ready: 0.15,
          room: room, exits: exits), mark: mark)
    }
    switch voice {
    case .unknown:
      return .stage(act(wrote + 10, spot: -50, exits: true))
    case .none(let known):
      return .stage(act(max(wrote + 3.2, known + 0.3), spot: -50, exits: true))
    case .at(let first, let known):
      let walk =
        Trip.turning + (title.width / Trip.brisk) * 1.18 + Trip.settling + 0.2
      let latest = first - walk
      if latest >= max(wrote + 0.6, known + 0.05) {
        let spare = latest - wrote
        let hold = min(spare, min(4.5, max(0.8, spare * 0.6)))
        return .stage(act(max(wrote + hold, known + 0.05), spot: mark, next: first))
      }
      let hop = first - 0.95
      if hop >= max(wrote + 0.3, known + 0.05) { return .stage(act(hop, spot: mark, next: first)) }
      return .corner(since: max(began, known))
    }
  }

  /// Every song begins with a walk to the mark, whatever comes next.
  static func enter(_ t: Double, from began: Double, to mark: Double) -> Pose {
    let u = unit((t - began) / 0.7)
    let x = mix(-40, mark, ease(u))
    return Pose(
      artist: .pencil, center: x, clock: t, travel: x + Pose.nib(.pencil),
      writing: ease((t - began - 0.55) / 0.28), stride: swell(ease(u)), opacity: ease(u / 0.3))
  }
  func dog(_ t: Double) -> Pose {
    if t < title.start { return Self.enter(t, from: began, to: mark) }
    if t < wrote {
      let tip = title.tip(at: t)
      return Pose(
        artist: .pencil, center: tip - Pose.nib(.pencil), clock: t, travel: tip,
        stride: ease((t - title.start) / 0.1))
    }
    if t < trip.leave {
      // Step back and look at it, then at you.
      let age = t - wrote
      var pose = Pose(
        artist: .pencil, center: title.right - Pose.nib(.pencil), clock: t, travel: title.right,
        writing: 1 - ease((age - 0.08) / 0.3), stride: 1 - ease(age / 0.16))
      let proud = swell((age - 0.1) / min(1.5, max(0.7, trip.leave - wrote)))
      let again = swell((age - 3) / 1.7)
      pose.attention = max(proud, 0.7 * again)
      pose.glance = max(proud, again)
      pose.squint = swell((age - 0.75) / 0.36)
      return pose
    }
    let press = ease((trip.edge(t, right: title.right) - title.x - 0.8) / 14)
    return trip.pose(t, tool: 0, moving: 0, pressing: press)
  }

  func titleAlpha(_ t: Double) -> Double {
    // By now it is known if there is time for a title at all.
    t < clear ? ease((t - began - 0.55) / 0.25) : 0
  }
  func artistAlpha(_ t: Double) -> Double {
    ease((t - wrote + 0.15) / 0.3) * (1 - ease((t - trip.leave + 0.1) / 0.24))
  }
}

/// The title and the artist, in the lettering of the song.
@MainActor final class Credit {
  let layer = CALayer()
  let title: Lettering
  private let byline: CALayer
  private let middle: Double
  /// The small version, for songs that start right away.
  private let corner = CALayer()
  let cornerWidth: Double

  /// Cut a long name short, at a word if possible.
  static func fit(_ text: String, _ font: NSFont, _ room: Double) -> String {
    func width(_ s: String) -> Double { (s as NSString).size(withAttributes: [.font: font]).width }
    let text = text.typeset
    guard width(text) > room else { return text }
    var words = text.split(separator: " ").map(String.init)
    while words.count > 2 {
      words.removeLast()
      let s = words.joined(separator: " ").trimmingCharacters(in: .punctuationCharacters) + "…"
      if width(s) <= room { return s }
    }
    var s = words.joined(separator: " ")
    while s.count > 1 && width(s + "…") > room { s.removeLast() }
    return s.trimmingCharacters(in: .whitespaces) + "…"
  }

  /// A title that writes itself, on the first line of the Dock.
  static func line(_ name: String, style: Style, width: Double, from began: Double) -> Line {
    let room = width - Score.inset - Score.margin
    let text = fit(name, style.font, room > 560 ? room * 0.66 : room)
    let start = began + Opening.entering
    let tokens = Timings.estimate(text, from: start, to: start + Opening.writing(text))
    let sheet = Sheet(rows: [LyricRow(tokens: tokens, exact: false)], source: "Title")
    return Score(width: width, sheet: sheet, style: style).lines[0]
  }

  init(_ track: Recording, line: Line, style: Style, width: Double, scale: Int) {
    let paper = style
    title = Lettering(line, font: style.font, scale: scale, style: style, artist: .pencil)
    let small = max(15, (style.size * 0.7 * 2).rounded() / 2)
    let room = width - line.right - 14 - 30
    let signature = style.signature(small)
    byline = Self.plate(
      [(Self.fit(track.artist, signature, max(60, room)), signature)], style: paper, scale: scale)
    byline.isHidden = room < 60
    byline.position.x = line.right + 14 - Self.pad
    let end = byline.isHidden ? line.right : line.right + 14 + byline.bounds.width - 2 * Self.pad
    middle = floor(width / 2 - (line.x + end) / 2)

    let limit = max(150, min(360, width * 0.3))
    let bold = NSFont(descriptor: style.font.fontDescriptor, size: small) ?? style.font
    let name = Self.fit(track.headline, bold, limit * 0.62)
    let left = limit - (name as NSString).size(withAttributes: [.font: bold]).width - 9
    let by = Self.plate(
      [(name, bold), (Self.fit(track.artist, signature, max(56, left)), signature)], style: paper,
      scale: scale)
    corner.addSublayer(by)
    corner.bounds.size = by.bounds.size
    corner.anchorPoint = .zero
    cornerWidth = by.bounds.width - 2 * Self.pad
    corner.position.x = width - 26 - cornerWidth - Self.pad
    layer.anchorPoint = .zero
    layer.sublayers = [title.root, byline, corner]
  }

  private static let pad = 8.0
  private static func plate(_ parts: [(String, NSFont)], style: Style, scale: Int) -> CALayer {
    let text = NSMutableAttributedString()
    for (i, part) in parts.enumerated() {
      let color = kCTForegroundColorFromContextAttributeName as NSAttributedString.Key
      if i > 0 {
        text.append(NSAttributedString(string: "  ", attributes: [.font: parts[0].1, color: true]))
      }
      text.append(NSAttributedString(string: part.0, attributes: [.font: part.1, color: true]))
    }
    let line = CTLineCreateWithAttributedString(text)
    let w = ceil(CTLineGetTypographicBounds(line, nil, nil, nil)) + 2 * pad
    let h = ceil(parts.map { $0.1.ascender - $0.1.descender }.max() ?? 20) + 12
    let base = 6 + ceil(parts.map { -$0.1.descender }.max() ?? 4)
    let ctx = CGContext(
      data: nil, width: Int(w) * scale, height: Int(h) * scale, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: Double(scale), y: Double(scale))
    ctx.setLineJoin(.round)
    ctx.setLineWidth(1.9)
    ctx.setStrokeColor(style.edge.withAlphaComponent(0.95).cgColor)
    ctx.setShadow(
      offset: CGSize(width: 0, height: -1), blur: 2.6, color: CGColor(gray: 0, alpha: 0.5))
    ctx.setTextDrawingMode(.stroke)
    ctx.textPosition = CGPoint(x: pad, y: base)
    CTLineDraw(line, ctx)
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.setFillColor(Style.color(style.paper).cgColor)
    ctx.setTextDrawingMode(.fill)
    ctx.textPosition = CGPoint(x: pad, y: base)
    CTLineDraw(line, ctx)
    let part = CALayer()
    part.contentsScale = Double(scale)
    part.anchorPoint = CGPoint(x: 0, y: base / h)
    part.position.y = 40
    part.bounds.size = CGSize(width: w, height: h)
    part.contents = ctx.makeImage()
    return part
  }

  /// - Parameter floor: The top of the Dock.
  func show(_ billing: Opening.Billing?, _ t: Double, floor: Double, fits: Bool, alone: Bool = false) {
    title.root.isHidden = true
    title.root.position.x = title.line.x - title.pad + (alone ? middle : 0)
    corner.isHidden = true
    byline.opacity = 0
    switch billing {
    case .stage(let opening) where alone:
      // Both at once. They come and go together.
      let alpha = ease((t - opening.began - 0.3) / 0.5) * (1 - ease((t - opening.trip.leave) / 0.35))
      byline.transform = CATransform3DMakeTranslation(middle, 0, 0)
      byline.opacity = Float(alpha)
      byline.position.y = floor + 40
      if alpha > 0 {
        title.root.position.y = floor + 27
        title.show(fill: .infinity, opacity: alpha)
      }
    case .stage(let opening):
      let alpha = opening.titleAlpha(t)
      if alpha > 0 {
        title.root.position.y = floor + 27
        title.show(
          fill: t < opening.wrote ? opening.title.tip(at: t) : .infinity, opacity: alpha,
          until: opening.trip.leave <= t
            ? opening.trip.edge(t, right: opening.title.right) : .infinity, time: t)
      }
      byline.opacity = Float(opening.artistAlpha(t))
      byline.position.y = floor + 40
    case .corner(let since):
      let age = t - since
      let alpha = ease((age - 0.1) / 0.4) * (1 - ease((age - Opening.corner + 0.6) / 0.5))
      corner.isHidden = alpha <= 0 || age < 0
      corner.opacity = Float(alpha)
      // Beside the first lines if there is room, otherwise above them.
      corner.position.y = floor + (fits ? 0 : 25)
    case nil: break
    }
  }
}
