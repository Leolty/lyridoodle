import AppKit
import QuartzCore

@MainActor
final class Stage {
  let panel: NSPanel
  let dock: Dock
  let score: Score
  let painter: Painter
  let root = CALayer(), words = CALayer(), lead = CALayer(), other = CALayer()
  let shade = CAGradientLayer()
  let style: Style
  private var cache = [Int: Lettering]()
  private func caption(_ index: Int, _ artist: Artist) -> Lettering {
    let key = 2 * index + (artist == .pencil ? 0 : 1)
    if let value = cache[key] { return value }
    if cache.count >= 9, let entry = cache.first(where: { $0.value.root.isHidden }) {
      entry.value.root.removeFromSuperlayer()
      cache.removeValue(forKey: entry.key)
    }
    let value = Lettering(
      score.lines[index], font: score.font, scale: painter.scale, style: style, artist: artist)
    words.addSublayer(value.root)
    cache[key] = value
    return value
  }
  var fading = 0.0, lift = 0.0, lastSample = -1.0, peak = 0.0
  var lastUpdate = 0.0, lastRest = -1.0, lastX = 0.0
  let origin = Painter.baseline

  init(_ dock: Dock, sheet: Sheet? = nil, style: Style = Style()) throws {
    self.style = style
    self.dock = dock
    let scale = Int(dock.screen.backingScaleFactor)
    painter = try Painter(scale: scale)
    painter.paint = Style.rgb(style.ink)
    score =
      sheet.map { Score(width: dock.rect.width, sheet: $0, style: style) }
      ?? Score(width: dock.rect.width, style: style)
    let bounds = CGRect(
      x: dock.rect.minX, y: dock.rect.maxY - origin, width: dock.rect.width,
      height: 115 + dock.magnification)
    panel = NSPanel(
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
    view.layer = root
    view.wantsLayer = true
    panel.contentView = view
    panel.setFrame(bounds, display: false)
    for actor in [other, lead] {
      actor.contentsScale = CGFloat(scale)
      actor.bounds.size = CGSize(width: Painter.width, height: Painter.height)
      actor.anchorPoint = CGPoint(x: 0.5, y: origin / Double(Painter.height))
      root.addSublayer(actor)
    }
    words.frame = root.bounds
    root.addSublayer(words)

    shade.startPoint = CGPoint(x: 0, y: 0.5)
    shade.endPoint = CGPoint(x: 1, y: 0.5)
    shade.frame = words.bounds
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
    lift += (peak - lift) * (1 - exp(-dt * 21))
    return Ridge(x: lastX, height: lift, tile: dock.tile)
  }

  func draw(_ clock: Double, pointer: CGPoint, asleep: Double = 0) {
    let cue = score.cue(at: clock)
    var writer = Pose.writer(cue, clock: clock)
    var buddy = Pose.partner(cue, score: score, clock: clock)
    let line = score.lines[cue.index]
    let before = max(0, line.start - clock)
    let afterLast = max(0, clock - line.end)
    let nextStart =
      cue.index + 1 < score.lines.count ? score.lines[cue.index + 1].start : Double.infinity
    let rest =
      score.live
      ? max(
        asleep, ease((before - 0.35) / 0.8),
        ease((afterLast - 0.2) / 0.66) * ease((nextStart - clock - 0.2) / 0.82)) : 0
    if rest > 0 {
      writer.stride *= 1 - rest
      writer.writing *= 1 - rest
      writer.still = rest
      buddy.still = rest
      buddy.stride *= 1 - rest
      buddy.writing *= 1 - rest
      if before > 0 {
        buddy.center = mix(buddy.center, 163, rest)
        buddy.opacity = mix(buddy.opacity, 0.8, rest)
      }
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let ridge = followPointer(pointer, now: CACurrentMediaTime())
    writer.ridge = ridge
    buddy.ridge = ridge
    let up = ridge.rise(at: writer.center)
    let returning = ridge.rise(at: buddy.center)
    func place(_ layer: CALayer, _ pose: Pose, _ floor: Double) {
      layer.position = CGPoint(x: pose.center, y: floor + origin)
      layer.setAffineTransform(CGAffineTransform(scaleX: pose.size, y: pose.size))
      layer.opacity = Float(pose.opacity)
    }
    place(lead, writer, up)
    place(other, buddy, returning)
    if asleep > 0 || buddy.stride > 0 || buddy.writing > 0 || buddy.turn > 0 || returning > 0.1
      || clock - lastRest > 0.08
    {
      painter.render([(writer, lead), (buddy, other)])
      lastRest = clock
    } else {
      painter.render([(writer, lead)])
    }
    words.opacity = Float(1 - rest)
    for item in cache.values where !item.root.isHidden { item.root.isHidden = true }
    let after = (cue.index + 1) % score.lines.count
    let next = score.lines[after]
    // Old ink is erased right to left. A new line always has priority.
    var previewDelay = 0.0
    if let i = cue.oldIndex, i != cue.index, i != after, score.lines[i].x > line.right,
      cue.passAge < 4
    {
      let old = caption(i, cue.artist.partner)
      let edge = cue.passAge < 0.36 ? old.line.right + 8 : buddy.eraser
      let conflict = old.line.x < next.right + 10 && old.line.right > next.x
      if conflict { previewDelay = 1.75 }
      let fade = conflict ? 1 - ease((cue.passAge - 1.3) / 0.45) : 1
      old.root.position.y = origin + 28 + returning
      old.show(
        fill: .infinity, opacity: fade * 0.55 * (1 - ease((cue.passAge - 1.15) / 1.6)), until: edge)
    }
    if cue.index > 0 {
      let previous = caption(cue.index - 1, cue.artist)
      if previous.line.pass == line.pass && cue.time - line.start < 0.65
        && (!cue.wraps || previous.line.x > next.right)
      {
        previous.root.position.y = origin + 28
        previous.show(fill: .infinity, opacity: 1 - ease((cue.time - line.start) / 0.65))
      }
    }
    if (!cue.wraps || next.right + 10 < line.x) && (!score.live || after != 0) {
      let upcoming = caption(after, cue.wraps ? cue.artist.partner : cue.artist)
      upcoming.root.position.y = origin + 28
      let arrive = ease((cue.time - line.start - previewDelay) / 0.33)
      let ready = ease((line.end - cue.time) / 0.32)
      upcoming.show(fill: -.infinity, opacity: arrive * (1 - (1 - style.preview) * ready))
    }
    let current = caption(cue.index, cue.artist)
    current.root.position.y = origin + 28 + up
    current.show(fill: cue.tip, opacity: 1)
    CATransaction.commit()
  }
}
