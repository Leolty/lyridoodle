import AppKit
import QuartzCore

@MainActor
final class Stage {
  lazy var panel: NSPanel = makePanel()
  let dock: Dock
  let score: Score
  let painter: Painter
  let root = CALayer(), words = CALayer(), lead = CALayer(), other = CALayer()
  let shade = CAGradientLayer()
  let style: Style
  let touch: Touch
  let flecks = Flecks()
  let bubble = Dream()
  private var opening: Opening?
  private let track: Recording?
  private(set) var departed = false
  private(set) var resting = false
  private(set) var pointerSettled = true
  private var cache = [Int: Lettering]()
  private var recent = [Int]()
  private(set) var preparedCount = 0
  private func caption(_ index: Int, _ artist: Artist) -> Lettering {
    let key = 2 * index + (artist == .pencil ? 0 : 1)
    if let value = cache[key] {
      if recent.last != key {
        recent.removeAll { $0 == key }
        recent.append(key)
      }
      return value
    }
    // A frame hides the old captions before it places the new ones. Hidden
    // alone is no eviction policy: it used to evict the incoming line itself.
    if cache.count >= 9, let key = recent.first(where:{cache[$0]?.root.isHidden == true}) {
      cache.removeValue(forKey:key)?.root.removeFromSuperlayer()
      recent.removeAll { $0 == key }
    }
    recent.append(key)
    preparedCount += 1
    let value = Lettering(
      score.lines[index], font: score.font, scale: painter.scale, style: style, artist: artist)
    words.addSublayer(value.root)
    cache[key] = value
    return value
  }
  // Build at most one additional caption in a quiet frame. A new pass
  // needs the opposite material even if the text happens to be identical.
  private func prepareAhead(_ cue: Cue) {
    let line = score.lines[cue.index]
    guard cue.time > line.start + 0.08, line.finish - cue.time > 0.18 else { return }
    var artist = cue.artist
    var index = cue.index
    for _ in 0..<2 {
      let next = (index + 1) % score.lines.count
      if score.live && next == 0 { break }
      if next == 0 || score.lines[next].pass != score.lines[index].pass {artist = artist.partner}
      if cache[next * 2 + (artist == .pencil ? 0:1)] == nil {
        _ = caption(next, artist)
        break
      }
      index = next
    }
  }

  var fading = 0.0, lift = 0.0, lastSample = -1.0, peak = 0.0
  private var lastPeakChange = 0.0
  var lastUpdate = 0.0, lastRest = -1.0, lastX = 0.0
  let origin = Painter.baseline

  init(
    _ dock: Dock, sheet: Sheet? = nil, style: Style = Style(), phrases: [Phrase] = Phrase.demo,
    renderer: Painter? = nil, centered: Bool = false, track: Recording? = nil
  )
    throws
  {
    self.track = track
    self.style = style
    touch = Touch(in: root, style: style, scale: Int(dock.screen.backingScaleFactor))
    self.dock = dock
    let scale = Int(dock.screen.backingScaleFactor)
    painter = try renderer ?? Painter(scale: scale)
    painter.paint = Style.rgb(style.ink)
    score =
      sheet.map { Score(width: dock.rect.width, sheet: $0, style: style) }
      ?? Score(width: dock.rect.width, phrases: phrases, style: style, centered: centered)
    let bounds = CGRect(
      x: dock.rect.minX, y: dock.rect.maxY - origin, width: dock.rect.width,
      height: 115 + dock.magnification)
    root.frame = CGRect(origin: .zero, size: bounds.size)
    for actor in [other, lead] {
      actor.zPosition = actor === lead ? 2 : 1
      actor.contentsScale = CGFloat(scale)
      actor.bounds.size = CGSize(width: Painter.width, height: Painter.height)
      actor.anchorPoint = CGPoint(x: 0.5, y: origin / Double(Painter.height))
    }
    flecks.layer.zPosition = 3
    words.frame = root.bounds
    root.sublayers = [words, other, lead, touch.stroke, flecks.layer, bubble.layer]

    shade.startPoint = CGPoint(x: 0, y: 0.5)
    shade.endPoint = CGPoint(x: 1, y: 0.5)
    shade.frame = words.bounds
    if let track {
      let intro = Opening(
        track: track, style: style, room: dock.rect.width - Score.inset - 30, scale: scale)
      opening = intro
      words.addSublayer(intro.layer)
    }
  }

  // The settings rehearsal uses just the layer tree and has no overlay window.
  private func makePanel() -> NSPanel {
    let bounds = CGRect(
      x: dock.rect.minX, y: dock.rect.maxY - origin, width: root.bounds.width,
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

  /// Keep one surface while an intro turns into lyrics or an estimated
  /// sheet is replaced by word timings. Remove the old contents atomically.
  func present(replacing prior: Stage?) {
    guard let prior, prior.panel.isVisible, prior.dock.rect == dock.rect,
      prior.dock.screen == dock.screen, prior.dock.magnification == dock.magnification,
      let host = prior.root.superlayer else {
      prior?.panel.orderOut(nil)
      panel.orderFrontRegardless()
      return
    }
    panel = prior.panel
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let old = prior.root
    host.addSublayer(root)
    if prior.track != track, prior.track != nil, track != nil,
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      let fade = CABasicAnimation(keyPath:"opacity")
      fade.fromValue = 1
      fade.toValue = 0
      fade.duration = 0.16
      fade.timingFunction = CAMediaTimingFunction(name:.easeOut)
      old.opacity = 0
      old.add(fade,forKey:"exit")
      DispatchQueue.main.asyncAfter(deadline:.now()+0.2) {old.removeFromSuperlayer()}
    } else {
      old.removeFromSuperlayer()
    }
    CATransaction.commit()
  }

  // Leave the rest of the line readable when the pointer visits the Dock.
  func followPointer(_ pointer: CGPoint, now: Double) -> Ridge {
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

  private func place(_ layer: CALayer, _ pose: Pose, _ floor: Double) {
      layer.position = CGPoint(x: pose.center, y: floor + origin)
      layer.setAffineTransform(CGAffineTransform(scaleX: pose.size, y: pose.size))
      layer.opacity = Float(pose.opacity)
    }

  func listen(age: Double, pointer: CGPoint, position: Double = 0) {
    var actor = Pose.listening(age)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    let ridge = followPointer(pointer, now: CACurrentMediaTime())
    if let opening, position <= age+1.4 {
      var (dog,fox) = opening.greeting(at:position,first:.infinity)
      let leave = ease((age-5.78)/1.28)
      for index in 0...1 {
        var pose = index == 0 ? dog : fox
        pose.turn = ease((age-5.38)/0.45)
        pose.center -= leave*132
        pose.travel += leave*132
        pose.stride = max(pose.stride,sin(.pi*leave))
        pose.opacity *= 1-ease((age-6.55)/0.49)
        if index == 0 {dog=pose} else {fox=pose}
      }
      dog.ridge=ridge
      fox.ridge=ridge
      words.isHidden = !opening.present(position,first:.infinity,floor:origin+ridge.rise(at:dog.center))
      other.isHidden=false
      place(lead,dog,ridge.rise(at:dog.center))
      place(other,fox,ridge.rise(at:fox.center))
      painter.render([(dog,lead),(fox,other)])
      return
    }
    actor.ridge = ridge
    words.isHidden = true
    other.isHidden = true
    touch.stroke.isHidden = true
    place(lead,actor,ridge.rise(at:actor.center))
    guard actor.opacity > 0 else { return }
    painter.render([(actor, lead)])
  }

  func draw(_ clock: Double, pointer: CGPoint, state: Interlude = .playing) {
    let cue = score.cue(at: clock)
    var writer = Pose.writer(cue, clock: clock)
    let handoff = Pose.handoff(cue, score: score, clock: clock)
    var buddy = handoff.pose
    let wipe = handoff.ink
    let line = score.lines[cue.index]
    let ink = style.tint(at: (cue.tip - line.x) / max(1, line.width))
    painter.paint = Style.rgb(ink)
    let before = max(0, line.start - clock)
    let afterLast = max(0, clock - line.end)
    let nextStart =
      cue.index + 1 < score.lines.count ? score.lines[cue.index + 1].start : Double.infinity
    var rest =
      score.live
      ? max(
        ease((before - 0.35) / 0.8),
        ease((afterLast - 0.2) / 0.66) * ease((nextStart - clock - 0.2) / 0.82)) : 0
    resting = rest >= 0.999 && (opening == nil || clock > 4)
    if abs(buddy.stride) < 0.001 && buddy.writing == 0 && buddy.turn == 0 && rest == 0 {
      buddy.idle(at: cue.passAge, remaining: cue.passEnd - cue.time)
    }
    let breath = line.breath(at: cue.time)
    if breath > 0 {
      writer.stride *= 1 - breath
      writer.glance = breath * 0.6
      writer.attention = breath * 0.65
    }
    if afterLast > 0 && afterLast < line.gap && !cue.wraps {
      let progress = unit(1 - (line.gap - afterLast) / min(0.45, line.gap))
      writer.stride = sin(.pi * progress)
    }
    if rest > 0 {
      let age = before > 0 ? clock : afterLast
      writer.waitForVerse(rest, elapsed: age, lead: true)
      // Let the return finish before folding paws, including in a gap.
      let settled = 1 - ease(max(buddy.stride, buddy.erase) / 0.2)
      buddy.waitForVerse(rest * settled, elapsed: age, lead: false)
      if before > 0, let opening, line.start >= 1.6 {
        let pair = opening.greeting(at:clock,first:line.start)
        // Settle into the first writing pose without crossing the animals.
        let greet = rest * (1-ease((clock-3.58)/0.66))
        writer.blendEntrance(pair.dog,greet)
        buddy.blendEntrance(pair.fox,greet)
      }
    }
    // Let the fox stay on the heels of the dog until his first steps.
    // The ordinary crossing fade is much too strong while they are parked.
    if score.live, opening != nil, cue.index == 0, line.start >= 1.6,
       clock > min(line.start-0.45,3.5), clock < cue.passEnd-1.35 {
      let restAtLeft = (1-ease((cue.tip - score.home)/51)) * ease((cue.passEnd-clock-1.35)/0.45)
      buddy.center = mix(buddy.center,26,restAtLeft)
      buddy.opacity = mix(buddy.opacity,0.8,restAtLeft)
      buddy.size = mix(buddy.size,0.87,restAtLeft)
    }
    if score.live && cue.index == score.lines.count - 1 && afterLast > 0 {
      let bow = sin(.pi * unit((afterLast - 0.05) / 0.78))
      writer.glance = bow
      writer.attention = bow
      writer.squint = sin(.pi * unit((afterLast - 0.55) / 0.32))
    }
    writer.react(state, lead: true, width: dock.rect.width)
    buddy.react(state, lead: false, width: dock.rect.width)
    if case .stopped(let t) = state { rest = max(rest, ease(t / 0.5)) }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let ridge = followPointer(pointer, now: CACurrentMediaTime())
    writer.ridge = ridge
    buddy.ridge = ridge
    let proximity = abs(pointer.x - dock.rect.minX - wipe.edge)
    buddy.erase *= (1 - ease(rest / 0.9)) * (1 - fading * (1 - ease((proximity - 55) / 93)))
    let up = ridge.rise(at: writer.center)
    let returning = ridge.rise(at: buddy.center)
    place(lead, writer, up)
    place(other, buddy, returning)
    bubble.layer.isHidden = true
    if writer.still > 0.3 && writer.turn == 0 {
      bubble.sleep(writer, floor: up + origin, ink: style.ink)
    }
    if case .stopped = state {
      departed = [writer, buddy].allSatisfy {
        $0.center < -53 || $0.center > dock.rect.width + 53 || $0.opacity < 0.01
      }
    }
    if rest > 0 || buddy.squint > 0 || buddy.stride > 0 || buddy.writing > 0 || buddy.turn > 0
      || returning > 0.1
      || abs(buddy.clock - lastRest) > 0.08
    {
      painter.render([(writer, lead), (buddy, other)])
      lastRest = buddy.clock
    } else {
      painter.render([(writer, lead)])
    }
    words.isHidden = false
    other.isHidden = false
    let credit = opening?.present(clock, first: score.lines[0].start, floor: origin + up) == true
    if case .stopped(let t) = state,credit {opening?.layer.opacity *= Float(1-ease(t/0.25))}
    words.opacity = credit ? 1 : Float(1 - rest)
    if rest >= 1 || credit {
      for item in cache.values { item.root.isHidden = true }
      flecks.layer.isHidden = true
      touch.stroke.isHidden = true
      CATransaction.commit()
      return
    }
    for item in cache.values where !item.root.isHidden { item.root.isHidden = true }
    let after = (cue.index + 1) % score.lines.count
    let next = score.lines[after]
    // Old ink is erased right to left. A new line always has priority.
    func awayFromPointer(_ x: Double) -> Double {
      let distance = abs(pointer.x - dock.rect.minX - x)
      return 1 - 0.94 * fading * (1 - ease((distance - 55) / 93))
    }
    flecks.layer.isHidden = true
    let previewDelay = wipe.previewDelay
    if let i = wipe.index {
      let old = caption(i, cue.artist.partner)
      if wipe.edge < old.line.right {
        flecks.wipe(
          buddy, at: wipe.edge, height: origin + 40 + returning, time: clock,
          ink: style.tint(at: (wipe.edge - old.line.x) / max(1, old.line.width)),
          strength: buddy.erase)
      }
      old.root.position.y = origin + 27 + returning
      old.show(fill: .infinity, opacity: wipe.opacity, until: wipe.edge)
    }
    if cue.index > 0, cue.time - line.start < 0.65 {
      let last = score.lines[cue.index-1]
      if last.pass == line.pass && last.gap < 0.86 && (!cue.wraps || last.x > next.right) {
        let previous = caption(cue.index-1,cue.artist)
        previous.root.position.y = origin + 27
        previous.show(fill:.infinity,opacity:1 - ease((cue.time-line.start)/0.65))
      }
    }
    let pickup =
      score.live && after != 0 && line.gap > 1.25 && next.start - clock < min(1.02,line.gap - 0.6) && afterLast > 0
    let gapPreview = cue.wraps && afterLast > 0.12 && line.gap > 0.28 && line.gap <= 1.25 && next.right + 10 >= line.x
    let preview = !cue.wraps || next.right + 10 < line.x
    let arrival = ease(min(cue.time-line.start,cue.passAge-previewDelay)/min(0.33,max(0.05,(line.end-line.start)*0.34)))
    if (!score.live || after != 0) && (pickup || gapPreview || (preview && arrival > 0)) {
      let upcoming = caption(after, cue.wraps ? cue.artist.partner : cue.artist)
      upcoming.root.position.y = origin + 27 + (pickup ? (cue.wraps ? returning : up) : 0)
      let ready = ease((line.end - cue.time) / 0.32)
      upcoming.show(
        fill: -.infinity, opacity: pickup || gapPreview ? 1 : arrival * (1 - (1 - style.preview) * ready))
    }
    let current = caption(cue.index, cue.artist)
    current.root.position.y = origin + 27 + up
    if !pickup && !gapPreview { current.show(fill: cue.tip, opacity: 1, time: cue.time) }
    touch.stroke.opacity = Float((1 - rest) * awayFromPointer(cue.tip))
    touch.draw(line: line, cue: cue, y: origin + 40 + up)
    prepareAhead(cue)
    CATransaction.commit()
  }
}
