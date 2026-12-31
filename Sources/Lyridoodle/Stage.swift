import AppKit
import QuartzCore

/// One song on the Dock: the words, the two animals and the window they are in.
@MainActor
final class Stage {
  /// How often the picture has to change to look right.
  enum Tempo: Double { case lively = 60, calm = 30, asleep = 20 }

  let dock: Dock
  let score: Score?
  let plan: Plan?
  let painter: Painter
  let style: Style
  let track: Recording?
  let billing: Opening.Billing?
  let root = CALayer(), words = CALayer()
  private(set) lazy var panel: NSPanel = makePanel()
  private(set) var tempo = Tempo.lively
  /// Both have left. Nothing stays on the screen.
  private(set) var departed = false
  private(set) var pointerSettled = true

  /// An animal, in a box that hides whatever is behind the edge of the Dock.
  final class Actor {
    let box = CALayer(), layer = CALayer()
    fileprivate var drawn = -Double.infinity
  }
  let actors: [Artist: Actor] = [.pencil: Actor(), .brush: Actor()]

  private let shade = CAGradientLayer()
  private let touch: Touch
  private var reduced = false
  private let flecks = Flecks()
  private let bubble = Dream()
  private let dots: Dots
  private let alone: Bool
  private let credit: Credit?
  private var captions = [Int: Lettering](), ordered = Set<Int>()

  private var fading = 0.0, lift = 0.0, lastSample = -1.0, peak = 0.0
  private var lastPeakChange = 0.0, lastUpdate = 0.0, lastX = 0.0
  private let origin = Painter.baseline
  private let side: Double

  /// - Parameters:
  ///   - began: Where in the song he starts to write the title. Without it, a
  ///     small credit appears at `joined`.
  ///   - turn: See `Score`.
  init(
    _ dock: Dock, sheet: Sheet? = nil, style: Style = Style(), renderer: Painter? = nil,
    centered: Bool = false, track: Recording? = nil, began: Double? = nil,
    voice: Opening.Voice = .unknown, joined: Double? = nil,
    turn: (at: Double, artist: Artist)? = nil
  ) throws {
    self.dock = dock
    self.style = style
    self.track = track
    let scale = Int(dock.screen.backingScaleFactor)
    let width = dock.rect.width
    painter = try renderer ?? Painter(scale: scale)
    touch = Touch(in: root, style: style, scale: scale)
    dots = Dots(style, scale: scale)
    alone = style.doodless == true
    side = max(0, min(40, dock.rect.minX - dock.screen.frame.minX, dock.screen.frame.maxX - dock.rect.maxX))

    var billing: Opening.Billing?
    if let track, width >= 380 {
      let title = Credit.line(track.headline, style: style, width: width, from: began ?? 0)
      if let began {
        billing = Opening.plan(title: title, began: began, voice: voice, room: width)
      } else if let joined {
        billing = .corner(since: joined)
      }
      credit = Credit(track, line: title, style: style, width: width, scale: scale)
    } else {
      credit = nil
    }
    self.billing = billing
    if let sheet, !sheet.rows.isEmpty {
      var corner: Score.Corner?
      if case .corner(let since) = billing, let credit {
        corner = .init(width: credit.cornerWidth, until: since + Opening.corner)
      }
      let score = Score(
        width: width, sheet: sheet, style: style, centered: centered, alone: alone, corner: corner, turn: turn)
      self.score = score
      if case .stage(let opening) = billing {
        plan = Plan(score, width: width, opening: opening)
      } else {
        plan = Plan(
          score, width: width, arrival: began, covered: score.creditFits ? -.infinity : corner?.until ?? -.infinity)
      }
    } else {
      score = nil
      plan = nil
    }

    root.anchorPoint = .zero
    root.bounds.size = CGSize(width: width, height: 140 + dock.magnification)
    root.position.x = side
    words.frame = root.bounds
    if let credit { words.addSublayer(credit.layer) }
    words.addSublayer(dots.layer)
    root.insertSublayer(words, at: 0)
    for who in [Artist.brush, .pencil] {
      let actor = actors[who]!
      actor.box.anchorPoint = .zero
      actor.box.addSublayer(actor.layer)
      actor.layer.contentsScale = CGFloat(scale)
      actor.layer.bounds.size = CGSize(width: Painter.width, height: Painter.height)
      actor.layer.anchorPoint = CGPoint(x: 0.5, y: origin / Double(Painter.height))
      root.addSublayer(actor.box)
    }
    flecks.layer.zPosition = 3
    root.addSublayer(flecks.layer)
    root.addSublayer(bubble.layer)
    shade.startPoint = CGPoint(x: 0, y: 0.5)
    shade.endPoint = CGPoint(x: 1, y: 0.5)
    shade.frame = words.bounds
  }

  // MARK: The window

  // Settings shows the same stage without a window of its own.
  private func makePanel() -> NSPanel {
    let bounds = CGRect(
      x: dock.rect.minX - side, y: dock.rect.maxY - origin, width: root.bounds.width + 2 * side,
      height: root.bounds.height)
    let panel = NSPanel(
      contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
    panel.collectionBehavior = [
      .canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary,
    ]
    panel.ignoresMouseEvents = true
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.canHide = false
    panel.isReleasedWhenClosed = false
    panel.animationBehavior = .none
    panel.isExcludedFromWindowsMenu = true
    panel.setAccessibilityElement(false)
    let view = NSView(frame: CGRect(origin: .zero, size: bounds.size))
    view.wantsLayer = true
    view.layer?.addSublayer(root)
    panel.contentView = view
    panel.setFrame(bounds, display: false)
    return panel
  }

  /// Take the place of an earlier stage in the same window, so nothing flashes.
  /// - Parameter seamless: The animals are exactly where they were.
  func present(replacing prior: Stage?, seamless: Bool) {
    guard let prior, prior.panel.isVisible, prior.dock.rect == dock.rect,
      prior.dock.screen == dock.screen, prior.dock.magnification == dock.magnification,
      let host = prior.root.superlayer
    else {
      prior?.panel.orderOut(nil)
      panel.orderFrontRegardless()
      return
    }
    panel = prior.panel
    fading = prior.fading
    lift = prior.lift
    peak = prior.peak
    lastX = prior.lastX
    lastUpdate = prior.lastUpdate
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    host.addSublayer(root)
    let old = prior.root
    // The words have just been found, somewhere in the middle of the song.
    if prior.plan == nil, plan != nil, actors.values.contains(where: { !$0.box.isHidden }),
      prior.actors.values.allSatisfy({ $0.box.isHidden })
    {
      let rise = CABasicAnimation(keyPath: "opacity")
      rise.fromValue = 0
      rise.toValue = 1
      rise.duration = 0.3
      root.add(rise, forKey: "enter")
    }
    if seamless {
      for actor in prior.actors.values { actor.box.isHidden = true }
      prior.touch.stroke.isHidden = true
      prior.flecks.layer.isHidden = true
      prior.bubble.layer.isHidden = true
    }
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 1
    fade.toValue = 0
    fade.duration = seamless ? 0.14 : 0.26
    fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
    old.opacity = 0
    old.add(fade, forKey: "exit")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { old.removeFromSuperlayer() }
    CATransaction.commit()
  }

  // MARK: The pointer

  // Leave the rest of the line readable when the pointer visits the Dock.
  private func followPointer(_ pointer: CGPoint, now: Double) -> Ridge {
    let x = pointer.x - dock.rect.minX
    let y = pointer.y - dock.rect.maxY
    let dt = min(0.1, max(0, now - lastUpdate))
    lastUpdate = now
    let near = x >= -40 && x <= dock.rect.width + 40 && y > -dock.rect.height - 1
    let target = near ? 1 - ease((y - 70) / 52) : 0
    fading += (target - fading) * (1 - exp(-dt * 19))
    if fading > 0.005 {
      let clear = CGColor(gray: 1, alpha: 1 - 0.94 * fading)
      let solid = CGColor(gray: 1, alpha: 1)
      shade.colors = [solid, solid, clear, clear, solid, solid]
      let w = dock.rect.width
      shade.locations = [
        0, unit((x - 148) / w), unit((x - 55) / w), unit((x + 55) / w), unit((x + 148) / w), 1,
      ].map { NSNumber(value: $0) }
      words.mask = shade
    } else if words.mask != nil {
      words.mask = nil
    }

    let previousPeak = peak
    // Only sample during a visit. Keep the previous peak across the
    // narrow spaces between icons, where the hit region falls to zero.
    if near && y < max(2, peak) && dock.magnification > 0 && x >= 0 && x < dock.rect.width {
      lastX = x
      if now - lastSample > 0.18 {
        lastSample = now
        let top = dock.rect.maxY
        if Dock.hit(pointer.x, top + 2) == dock.window {
          peak =
            Dock.edge(
              outside: top + dock.magnification + 18, inside: top,
              contains: { Dock.hit(pointer.x, $0) == dock.window }) + 1 - top
        } else if peak == 0 && y < 0 {
          peak = dock.magnification * 0.7
        }
      }
    } else {
      peak = 0
      lastSample = -1
    }
    if peak != previousPeak { lastPeakChange = now }
    lift += (peak - lift) * (1 - exp(-dt * 21))
    pointerSettled =
      abs(fading - target) < 0.005 && abs(lift - peak) < 0.1
      && (peak == 0 || now - lastPeakChange > 0.55)
    return Ridge(x: lastX, height: lift, tile: dock.tile)
  }
  private func awayFromPointer(_ x: Double, _ pointer: CGPoint) -> Double {
    let distance = abs(pointer.x - dock.rect.minX - x)
    return 1 - 0.94 * fading * (1 - ease((distance - 55) / 93))
  }

  // MARK: One frame

  func draw(_ t: Double, pointer: CGPoint, state: Interlude = .playing) {
    let now = CACurrentMediaTime()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let ridge = followPointer(pointer, now: now)

    var poses = [Pose]()
    var singer: Artist?
    if alone {
      // The Dock is all theirs: the words'.
    } else if let plan {
      singer = plan.score.artist(plan.score.lines[plan.score.index(at: t)].pass)
      poses = [plan.pose(singer!, t), plan.pose(singer!.partner, t)]
    } else if case .stage(let opening) = billing {
      singer = .pencil
      poses = [opening.dog(t)]
    }
    for i in poses.indices {
      poses[i].react(state, lead: i == 0, width: dock.rect.width)
      if reduced { poses[i].reduceMotion() }
      poses[i].ridge = ridge
    }

    let rise = poses.first.map { ridge.rise(at: $0.center) } ?? 0
    var leaving = 0.0
    if case .stopped(let age) = state { leaving = ease(age / 0.5) }
    let writing = write(t, floor: origin + rise, pointer: pointer, singer: poses.first)
    if leaving > 0 { for i in poses.indices { poses[i].erase *= 1 - leaving } }
    words.opacity = Float(1 - leaving)
    touch.stroke.opacity *= Float(1 - leaving)
    flecks.layer.opacity *= Float(1 - leaving)

    var due = [(Pose, CALayer)]()
    var moving = writing
    var asleep = true
    for (i, pose) in poses.enumerated() {
      let actor = actors[pose.artist]!
      let floor = origin + ridge.rise(at: pose.center)
      actor.box.zPosition = i == 0 ? 2 : 1
      let hidden = pose.opacity < 0.01 || pose.air < -48
      actor.box.isHidden = hidden
      // Behind the edge of the Dock, whatever is below it can't be seen.
      let cut = pose.air == 0 ? -60 : floor - 1
      actor.box.bounds = CGRect(x: 0, y: cut, width: dock.rect.width, height: 260)
      actor.box.position = CGPoint(x: 0, y: cut)
      actor.box.masksToBounds = pose.air != 0
      actor.layer.position = CGPoint(x: pose.center, y: floor + pose.air)
      actor.layer.setAffineTransform(CGAffineTransform(scaleX: pose.size, y: pose.size))
      actor.layer.opacity = Float(pose.opacity)
      let busy =
        pose.stride > 0 || pose.turn > 0 || pose.erase > 0 || pose.writing > 0 || pose.air != 0
        || pose.paw > 0
      moving = moving || (busy && !hidden)
      asleep = asleep && (hidden || pose.still > 0.95)
      // The one who only sits there breathes at a slower rate.
      if !hidden, busy || pose.squint > 0 || abs(now - actor.drawn) > 0.045 {
        due.append((pose, actor.layer))
        actor.drawn = now
      }
    }
    for who in actors.keys where !poses.contains(where: { $0.artist == who }) {
      actors[who]!.box.isHidden = true
    }
    if !due.isEmpty { painter.render(due) }

    bubble.layer.isHidden = true
    if !reduced, let dozing = poses.first(where: { $0.still > 0.3 && $0.turn == 0 && $0.air == 0 }) {
      bubble.sleep(
        dozing, floor: origin + ridge.rise(at: dozing.center), ink: style.ink)
    }
    if case .stopped = state {
      departed = poses.allSatisfy {
        $0.center < -53 || $0.center > dock.rect.width + 53 || $0.opacity < 0.01
      }
    }
    if plan == nil, case .stage(let opening) = billing {
      departed = departed || (alone ? t > opening.trip.leave + 0.4
        : t > opening.trip.leave && (poses.first?.opacity ?? 0) < 0.01)
    }
    tempo = moving || lift > 0.1 ? .lively : asleep ? .asleep : .calm
  }

  /// The words, the wet edge and the crumbs. Tells whether something moves.
  private func write(_ t: Double, floor: Double, pointer: CGPoint, singer: Pose?) -> Bool {
    credit?.show(billing, t, floor: floor, fits: score?.creditFits ?? true, alone: alone)
    for caption in captions.values where !caption.root.isHidden { caption.root.isHidden = true }
    flecks.layer.isHidden = true
    touch.stroke.isHidden = true
    painter.paint = Style.rgb(style.ink)
    dots.show(plan?.rest(t), t, floor: floor, middle: alone ? dock.rect.width / 2 : nil)
    if alone { return speak(t, floor: floor) }

    if case .stage(let opening) = billing, t < opening.clear {
      let title = opening.title
      if t >= title.start && t < opening.wrote {
        let cue = Cue(index: 0, artist: .pencil, time: t, tip: title.tip(at: t), lift: 0)
        ink(title, cue, floor: floor, pointer: pointer)
        return true
      }
      if t > opening.trip.leave {
        rub(opening.trip.edge(t, right: title.right), title, by: opening.dog(t), t, floor: floor)
        return true
      }
      return t < title.start || t < opening.wrote + 0.5
    }
    guard let plan, let score else { return false }
    let index = score.index(at: t)
    var moving = false
    for i in max(0, index - 9)...min(score.lines.count - 1, index + 3) {
      let line = score.lines[i]
      let edge = plan.edge(i, t)
      let alpha = plan.alpha(i, t)
      guard alpha > 0, edge > line.x + 0.8 else { continue }
      let words = caption(i)
      words.root.position.y = floor + 27 + plan.raised(i, t) * (style.size * 1.3 + 5)
      let sung = t >= line.start
      let current = i == index && sung
      let ready = sung ? 1 : ease(1 - (line.start - t) / 0.32)
      words.show(
        fill: current ? score.cue(at: t).tip : sung ? .infinity : -.infinity,
        opacity: alpha * mix(style.preview, 1, ready), until: edge, time: current ? t : nil, clock: t)
      if alpha < 1 || (edge.isFinite && edge < line.right) { moving = true }
      if edge < line.right, let turn = plan.lines[i].turn {
        let who = score.artist(turn)
        let pose = plan.pose(who, t)
        if pose.air == 0 { rub(edge, line, by: pose, t, floor: floor) }
      }
    }
    let cue = score.cue(at: t)
    let line = score.lines[index]
    if t >= line.start && t < line.end {
      ink(line, cue, floor: floor, pointer: pointer)
      moving = true
    }
    prepare(t, index)
    return moving
  }

  /// Only the words, one line at a time. The next one takes the place of the
  /// last with a small step up, the way a page of lyrics moves on.
  private func speak(_ t: Double, floor: Double) -> Bool {
    if case .stage(let opening) = billing, t < opening.trip.leave + 0.35 {
      return t < opening.began + 0.9 || t > opening.trip.leave
    }
    guard let score else { return false }
    let index = score.index(at: t)
    var moving = false
    for i in max(0, index - 2)...min(score.lines.count - 1, index + 1) {
      let line = score.lines[i]
      let show = score.solo(i)
      let come = ease((t - show.enter) / show.rise), go = ease((t - show.leave) / 0.26)
      guard come > 0, go < 1 else { continue }
      let words = caption(i), sung = t >= line.start
      let ready = sung ? 1 : ease(1 - (line.start - t) / 0.32)
      words.root.position.y = floor + 27 + (reduced ? 0 : -6 * (1 - come) + 8 * go)
      words.show(
        fill: !sung ? -.infinity : t < line.end ? line.tip(at: t) : .infinity,
        opacity: come * (1 - go) * mix(style.preview, 1, ready), time: sung && t < line.end ? t : nil, clock: t)
      moving = moving || come < 1 || go > 0 || (sung && t < line.end + 0.5)
    }
    prepare(t, index)
    return moving
  }

  private func ink(_ line: Line, _ cue: Cue, floor: Double, pointer: CGPoint) {
    painter.paint = Style.rgb(style.tint(at: (cue.tip - line.x) / max(1, line.width)))
    guard !reduced else { return }
    touch.draw(line: line, cue: cue, y: floor + 40)
    touch.stroke.opacity = Float(awayFromPointer(cue.tip, pointer))
  }
  private func rub(_ edge: Double, _ line: Line, by pose: Pose, _ t: Double, floor: Double) {
    guard !reduced, edge < line.right, pose.erase > 0.05 else { return }
    flecks.wipe(
      pose, at: edge, height: floor + 40, time: t,
      ink: style.tint(at: (edge - line.x) / max(1, line.width)), strength: pose.erase)
  }

  // MARK: Lettering

  private func order(_ i: Int) -> Lettering.Order {
    let line = score!.lines[i]
    return .init(
      line: line, font: score!.font, scale: painter.scale, style: style,
      artist: score!.artist(line.pass))
  }
  private func caption(_ i: Int) -> Lettering {
    // Only after a jump in the song is one needed before it was ordered.
    captions[i] ?? keep(i, order(i).draw())
  }
  @discardableResult private func keep(_ i: Int, _ pictures: Lettering.Pictures) -> Lettering {
    // Prefetched layers arrive outside the display transaction. Never let
    // Core Animation fade a cached caption in or out on its own clock.
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    let made = Lettering(order(i), pictures)
    words.addSublayer(made.root)
    captions[i] = made
    ordered.remove(i)
    return made
  }
  /// Letter one line at a time, long before it is needed, and let go of the
  /// ones that are done.
  private func prepare(_ t: Double, _ index: Int) {
    guard let plan else { return }
    for (i, old) in captions where i < index - 9 || i > index + 6 || plan.lines[i].gone < t - 4 {
      old.root.removeFromSuperlayer()
      captions[i] = nil
    }
    for i in index..<min(plan.lines.count, index + 6)
    where captions[i] == nil && !ordered.contains(i) && plan.lines[i].appear < t + 5
      && plan.lines[i].gone > t
    {
      ordered.insert(i)
      Lettering.prepare(order(i)) { [weak self] pictures in
        guard let self, self.captions[i] == nil else { return }
        self.keep(i, pictures)
      }
    }
  }
}
