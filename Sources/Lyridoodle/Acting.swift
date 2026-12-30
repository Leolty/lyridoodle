import Foundation

/// The score freezes at the last sample. Small reactions use a separate
/// clock, so the writing point stays on its syllable for the whole pause.
enum Interlude {
  case playing
  case paused(Double)
  case stopped(Double)
  static let settleTime = 3.8
  static let exitTime = 9.5
  static func wake(_ artist: Artist) -> Double { artist == .pencil ? 4.62 : 3.78 }
}

extension Pose {
  mutating func react(_ state: Interlude, lead: Bool, width: Double) {
    let dog = artist == .pencil
    switch state {
    case .playing: break
    case .paused(let age):
      let t = min(Interlude.settleTime, age)
      clock += t
      let listen = ease((t - 0.14) / 0.32) * (1 - ease((t - 1.33) / 0.65))
      let pat = ease((t - 0.34) / 0.43) * (1 - ease((t - 1.43) / 0.38))
      stride *= 1 - ease(t / 0.31)
      if lead {
        attention = listen
        paw = pat * (dog ? 1 : 0.57)
        // A small double take, followed by a single slow blink.
        glance = listen * (0.63 + 0.37 * ease((t - 0.8) / 0.18))
        squint = sin(.pi * unit((t - 1.83) / 0.5))
      } else {
        squint = ease((t - 1.6) / 1.5)
      }
    case .stopped(let t):
      clock += t
      let wake = Interlude.wake(artist)
      let sleep = ease(t / 0.9) * (1 - ease((t - wake) / 0.45))
      let relax = ease(t / 0.65)
      still = max(still * (1 - relax), sleep)
      writing *= 1 - relax
      erase *= 1 - relax
      stretch *= 1 - relax
      stride *= 1 - relax
      let leave = t - wake
      let left = center < width / 2
      let endpoint = left ? -60.0 : width + 60
      let toEdge = abs(endpoint - center)
      let journey = max(1.15, toEdge / 244)
      let walk = unit((leave - 0.89) / journey)
      let distance = toEdge * (walk * 0.73 + ease(walk) * 0.27)
      let bye = ease((leave - 0.19) / 0.29) * (1 - ease((leave - 0.64) / 0.38))
      turn = mix(turn, 0.5, ease(leave / 0.46))
      turn = mix(turn, left ? 1 : 0, ease((leave - 0.58) / 0.4))
      // Wake with a small smile. One natural blink can otherwise fall
      // halfway through the turn and leave the eyes half closed twice.
      squint = ease(leave / 0.15) * (1 - ease((leave - 0.16) / 0.17))
      attention = bye
      paw = bye * (dog ? 1 : 0.46)
      center += left ? -distance : distance
      travel += distance
      stride += ease((leave - 0.78) / 0.27)
      // On a long Dock, let the last few steps disappear into the edge.
      opacity *= 1 - ease((t - Interlude.exitTime + 0.55) / 0.54)
    }
  }

  mutating func waitForVerse(_ rest: Double, elapsed: Double, lead: Bool) {
    let sniff = sin(.pi * unit((elapsed - 0.28) / 1.44))
    let doze = ease((elapsed - (lead ? 4.2 : 1.9)) / 1.48)
    writing *= 1 - rest
    erase *= 1 - rest
    stretch *= 1 - rest
    stride *= 1 - rest
    still = rest * doze
    if lead {
      attention = rest * sniff
      glance = rest * sniff
      paw = rest * sin(.pi * unit((elapsed - 1.8) / 1.22))
    }
  }
}

extension Pose {
  /// Give a slow network lookup a little life. The dog searches the edge
  /// of the Dock once, then goes home if there is still nothing to sing.
  static func listening(_ age: Double) -> Pose {
    let t = max(0, age - 0.85)
    let arrive = ease(t / 0.87)
    let leave = ease((t - 5.78) / 1.08)
    let turn = ease((t - 5.32) / 0.48)
    let sniff = sin(.pi * unit((t - 0.92) / 1.18))
    let ear = sin(.pi * unit((t - 2.20) / 1.02))
    let center = mix(-51, 69, arrive) - 122 * leave
    var dog = Pose(
      artist: .pencil, center: center, clock: t, travel: turn > 0.5 ? 138 - center : center,
      writing: 0, turn: turn, stride: sin(.pi * (arrive + leave)) * sin(.pi * (arrive + leave)),
      opacity: ease(t / 0.28) * (1 - ease((t - 6.42) / 0.43)))
    dog.glance = sniff
    dog.attention = ear + 0.5 * sniff
    dog.paw = ear
    dog.squint = sin(.pi * unit((t - 4.32) / 0.48))
    return dog
  }

  /// The quiet partner steals a look, then settles. Time this to a gap
  /// between phrases so a rapid pair of lines always takes precedence.
  mutating func idle(at elapsed: Double, remaining: Double) {
    let beat = elapsed.truncatingRemainder(dividingBy: 12)
    let wake = ease((remaining - 1.35) / 0.78)
    let stretch = wake * sin(.pi * unit((beat - 4.8) / 1.8))
    let drowse = wake * ease((beat - 7.6) / 1.6) * (1 - ease((beat - 10.7) / 1.15))
    glance = stretch
    attention = stretch * 0.45
    paw = stretch * 0.34
    still = drowse * 0.8
    squint = drowse
  }
}

extension Cue {
  var progress: Double { unit(passAge / max(0.001, passEnd - passStart)) }
  func quickReturn(in score: Score) -> Bool {
    guard let oldIndex else { return false }
    let span = passEnd - passStart
    return span < 1.4 || score.lines[oldIndex].right - score.home > 550 * span
  }
}

extension Pose {
  /// A quick pickup can leave less time than a turn and a walk back.
  /// Let the returning artist disappear behind the writer and emerge at
  /// the starting mark. The writer's clock and contact never accelerate.
  static func relay(_ cue: Cue, score: Score, clock: Double) -> Pose {
    handoff(cue, score: score, clock: clock).pose
  }

  static func handoff(_ cue: Cue, score: Score, clock: Double) -> (pose: Pose, ink: Wipe) {
    var buddy = partner(cue, score: score, clock: clock)
    if cue.quickReturn(in: score) {
      let fraction = cue.progress
      let progress = ease((fraction - 0.32) / 0.28)
      let fade = 1 - ease((fraction - 0.05) / 0.27)
      let arrive = ease((fraction - 0.60) / 0.29)
      let mark = score.home - Pose.nib(buddy.artist)
      buddy.center = mix(buddy.center, mark - 13 * (1 - arrive), progress)
      buddy.opacity = buddy.opacity * fade + arrive
      buddy.turn *= 1 - progress
      buddy.erase *= fade
      buddy.writing = mix(buddy.writing, 1, progress)
      buddy.travel = mix(buddy.travel, score.home - 13 * (1 - arrive), progress)
      buddy.stride = mix(buddy.stride, sin(.pi * arrive), progress)
      buddy.size = mix(buddy.size, 1, arrive)
    }
    // Keep the outgoing pose through the weight transfer. Let the incoming
    // animal lift its first paw in anticipation, with the exact gait phase
    // that the writing rig will sample on the first syllable.
    if let old = cue.oldIndex, cue.passAge < 0.10 {
      let settle = ease(cue.passAge / 0.10)
      let step = score.lines[old].departure
      let period = Pose.cycle(buddy.artist)
      let delta = (step - buddy.travel).remainder(dividingBy: period)
      buddy.travel += delta * (1 - settle)
      buddy.stride = mix(1, buddy.stride, settle)
    }
    if cue.wraps && (!score.live || cue.index + 1 < score.lines.count) {
      let remaining = score.lines[cue.index].finish - cue.time
      let lead = min(0.16, (cue.passEnd - cue.passStart) * 0.10)
      if remaining < lead && lead > 0 {
        let lift = ease(1 - remaining / lead)
        buddy.travel = score.home
        buddy.stride = mix(buddy.stride, 1, lift)
        buddy.opacity = mix(buddy.opacity, 1, lift)
        buddy.size = mix(buddy.size, 1, lift)
      }
    }
    let ink = cue.wipe(in: score, returning: buddy)
    buddy.erase = ink.pressure
    return (buddy, ink)
  }
}

/// The previous caption, its crumbs and the returning pose all sample the same cut.
/// Seeking across a handoff requires no remembered animation state.
struct Wipe {
  var index: Int?
  var edge = 0.0
  var opacity = 0.0
  var pressure = 0.0
  var previewDelay = 0.0
}
extension Cue {
  func wipe(in score: Score, returning pose: Pose) -> Wipe {
    let after = (index + 1) % score.lines.count
    guard let oldIndex, oldIndex != index, oldIndex != after else { return Wipe() }
    let old = score.lines[oldIndex]
    let line = score.lines[index]
    // Never resurrect ink after a long instrumental break, or under a new line.
    guard old.x > line.right + 6, old.gap < 0.86 else { return Wipe() }
    let next = score.lines[after]
    let conflict = (!score.live || after != 0) && old.x < next.right + 10 && old.right > next.x
    let fast = quickReturn(in: score)
    let clearBy =
      fast
      ? max(0.001, 0.32 * (passEnd - passStart))
      : min(1.75, max(0.22, line.end - passStart - 0.48))
    let fade = conflict || fast ? 1 - ease((passAge / clearBy - 0.6) / 0.4) : 1
    let edge = passAge < 0.36 ? old.right + 8 : pose.eraser
    var result = Wipe(previewDelay: conflict ? clearBy : 0)
    guard edge > old.x + 0.8 else { return result }
    let alpha = fade * (1 - ease((passAge - 1.15) / 1.6)) * (1 - ease((old.gap - 0.2) / 0.66))
    guard alpha > 0.035 else { return result }
    result.index = oldIndex
    result.opacity = 0.6 * alpha
    result.edge = edge
    let contact = ease((edge - old.x - 0.8) / 14) * ease((alpha - 0.10) / 0.54)
    result.pressure = pose.erase * contact
    return result
  }
}

extension Pose {
  mutating func blendEntrance(_ pose: Pose, _ u: Double) {
    center=mix(center,pose.center,u)
    travel=mix(travel,pose.travel,u)
    writing=mix(writing,pose.writing,u)
    stride=mix(stride,pose.stride,u)
    turn=mix(turn,pose.turn,u)
    opacity=mix(opacity,pose.opacity,u)
    size=mix(size,pose.size,u)
    glance=mix(glance,pose.glance,u)
    attention=mix(attention,pose.attention,u)
    paw=mix(paw,pose.paw,u)
    squint=mix(squint,pose.squint,u)
    still *= 1-u
  }
}
