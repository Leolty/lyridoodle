import Foundation
import simd

/// Points relative to the centre of the animal, y up, positive z towards us.
typealias V = SIMD3<Float>
typealias F4 = SIMD4<Float>
func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
struct Bone {
  var start, end: F4
}

struct Pose {
  var artist: Artist
  var center: Double
  var clock: Double
  var travel: Double
  var writing: Double = 1
  var turn: Double = 0
  var erase: Double = 0
  var stride: Double = 1
  var stretch: Double = 0
  var size: Double = 1
  var opacity: Double = 1

  var ridge = Ridge()
  var still = 0.0
  var attention = 0.0, paw = 0.0, glance = 0.0, squint = 0.0
  /// Hold still in a square profile, like a turnaround sheet.
  var sheet = false

  /// Where each tool sits, measured along the Dock from the middle of the
  /// animal. He leads with the pencil. She trails the brush.
  static func nib(_ artist: Artist) -> Double { artist == .pencil ? 29 : -17 }
  /// Short legs take short quick steps.
  static func cycle(_ artist: Artist) -> Double { artist == .pencil ? 28 : 26 }
  static func rubber(_ artist: Artist) -> Double { artist == .pencil ? 29 : 24 }

  static func writer(_ cue: Cue, clock: Double) -> Pose {
    let dog = cue.artist == .pencil
    let offset = -nib(cue.artist) + (dog ? -5 : 4) * cue.lift
    return Pose(
      artist: cue.artist, center: cue.tip + offset, clock: clock, travel: cue.tip,
      stride: 1 - cue.lift * 0.8, stretch: cue.lift)
  }

  static func partner(_ cue: Cue, score: Score, clock: Double) -> Pose {
    let who = cue.artist.partner
    let dog = who == .pencil
    let ready = ease((cue.time - cue.passEnd + 1.35) / 1.17)
    let home = score.home - nib(who)
    let start = cue.oldIndex.map { score.lines[$0].departure } ?? home
    let t = cue.oldIndex == nil ? 20 : cue.passAge
    let length = min(5.6, min(0.70 * (cue.passEnd - cue.passStart), max(1.2, (start - home) / 215)))
    let back = unit((t - 0.36) / length)
    let reach = ease((t - 0.06) / 0.30)
    // She backs up on tiptoe until her nose reaches the start of the old line.
    let wipe = reach * (1 - ease((back - 0.46) / 0.13))
    let turn =
      (dog ? ease(t / 0.36) : ease((back - 0.56) / 0.12)) * (1 - ease((back - 0.87) / 0.13))
    let rest = min(1 - ready, ease((back - 0.61) / 0.39))
    let wait = mix(home, dog ? 56 : 39, rest)
    let from = start - (dog ? rubber(who) : mix(nib(who), rubber(who), reach))
    let center = mix(from, wait, back * 0.65 + ease(back) * 0.35)
    let returning = reach * (1 - ease((back - 0.84) / 0.16))
    let overlap = 1 - ease((abs(center - writer(cue, clock: clock).center) - 20) / 62)
    let walking = max(returning, sin(.pi * ready)) * (1 - 0.86 * sin(turn * .pi))
    // Keep the paws in phase on the way back. Reverse travel when the
    // body turns, independently of the next lyric's preparation cue.
    let directionChange = ease((back - 0.87) / 0.13)
    let travel = mix(2 * wait - center, center, directionChange)
    var partner = Pose(
      artist: who, center: center, clock: clock, travel: travel,
      writing: max(ready, 1 - ease(t / 0.28)), turn: turn, erase: wipe,
      stride: walking, size: 1 - 0.12 * rest - 0.17 * overlap,
      opacity: (1 - 0.2 * rest - 0.22 * returning) * (1 - 0.93 * overlap))
    // A satisfied blink as the eraser swings round. The nose passes
    // in front of the far eye during the first half of this pivot.
    if dog && t < 0.36 {
      partner.squint = ease((turn - 0.07) / 0.16) * (1 - ease((turn - 0.47) / 0.18))
    }
    return partner
  }

  var eraser: Double { center + size * Self.rubber(artist) }
  /// They stand a little towards us, so there is a chest behind every nose.
  static let quarter: Float = 0.44
  var quarter: Float { sheet ? 0 : Self.quarter }
  var yaw: Float { mix(quarter, .pi - quarter, Float(turn)) }
  /// The camera is a long lens just above their ears, so it looks down at a
  /// brow and not up at a chin.
  static let lens: Float = 230, eye: Float = 48
  static let tilt = (40 - eye) / lens
  /// Where the Dock is, for a body whose tool is this near to us.
  func floor(_ pivot: Float) -> Float { -Self.eye * pivot / Self.lens }
  func depth(_ v: F4) -> Float { v.x * sin(yaw) + v.z * cos(yaw) }
  func across(_ v: F4) -> Float { v.x * cos(yaw) - v.z * sin(yaw) }
  var phase: Float {
    Float(travel.truncatingRemainder(dividingBy: 3600)) * 2 * .pi / Float(Self.cycle(artist))
  }
  var time: Float { Float(clock.truncatingRemainder(dividingBy: 600)) }
  var blink: Float {
    let t = (clock + (artist == .pencil ? 0 : 1.58)).truncatingRemainder(dividingBy: 6.8)
    let natural =
      Float((1 - still) * (1 - squint))
      * Float(
        min(1, ease(abs(t - 2.21) / 0.094), ease(abs(t - 5.72) / 0.082), ease(abs(t - 5.98) / 0.07))
      )
    return max(natural, Float(attention) * (1 - Float(still)))
  }

  /// The body is defined in its own coordinates. The camera turns around the
  /// rig in Metal. The writing point stays fixed even as the spine uncoils.
  func bones() -> [Bone] { Puppet(self).bones }
}

/// The axes of a head: towards the nose, out of the crown and across the ears.
struct Skull {
  let forward, up, side: V
  init(_ aim: V, tilt: Float = 0) {
    forward = simd_normalize(aim)
    let level = simd_normalize(V(0, 1, 0) - forward * forward.y)
    let across = simd_cross(forward, level)
    up = level * cos(tilt) + across * sin(tilt)
    side = simd_cross(forward, up)
  }
  static func * (f: Skull, v: V) -> V { f.forward * v.x + f.up * v.y + f.side * v.z }
  func local(_ v: V) -> V { V(simd_dot(v, forward), simd_dot(v, up), simd_dot(v, side)) }
}
