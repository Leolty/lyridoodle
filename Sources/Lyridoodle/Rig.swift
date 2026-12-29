import Foundation
import simd

/// Points relative to the centre of the animal, y up, positive z towards us.
typealias V = SIMD3<Float>
typealias F4 = SIMD4<Float>
private func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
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

  static func writer(_ cue: Cue, clock: Double) -> Pose {
    let dog = cue.artist == .pencil
    let offset = dog ? -39 - 5 * cue.lift : 19 + 4 * cue.lift
    return Pose(
      artist: cue.artist, center: cue.tip + offset, clock: clock, travel: cue.tip,
      stride: 1 - cue.lift * 0.8, stretch: cue.lift)
  }

  static func partner(_ cue: Cue, score: Score, clock: Double) -> Pose {
    let who = cue.artist.partner
    let dog = who == .pencil
    let ready = ease((cue.time - cue.passEnd + 1.35) / 1.17)
    let home = score.home + (dog ? -39.0 : 19.0)
    let start = cue.oldIndex.map { score.lines[$0].right } ?? home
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
    let from = start + (dog ? -39 : 19 - 43 * reach)
    let center = mix(from, wait, back * 0.65 + ease(back) * 0.35)
    let returning = reach * (1 - ease((back - 0.84) / 0.16))
    let overlap = 1 - ease((abs(center - writer(cue, clock: clock).center) - 20) / 62)
    let walking = max(returning, sin(.pi * ready)) * (1 - 0.86 * sin(turn * .pi))
    var partner = Pose(
      artist: who, center: center, clock: clock, travel: ready > 0 ? center : -center,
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

  // From the middle of the skull to the middle of the nose.
  static let dogMuzzle: Float = 16.6, foxMuzzle: Float = 12.4

  var eraser: Double { center + size * (artist == .pencil ? 39 : 24) }
  var yaw: Float { Float(turn) * .pi }
  var phase: Float {
    Float(travel.truncatingRemainder(dividingBy: 3600)) * 2 * .pi / (artist == .pencil ? 36 : 32)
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

  // The body is defined in its own coordinates. The camera turns around the
  // rig in Metal. Keep the writing point fixed even as the spine uncoils.
  func bones() -> [Bone] {
    let dog = artist == .pencil
    let still = Float(self.still)
    let motion = Float(stride)
    let up = Float(writing)
    let hold = Float(stretch)
    let rub = Float(erase)
    let breath = sin(time * 3.1) * (1 - motion)
    let swing = sin(phase)
    let beat = -cos(2 * phase - 0.6)
    let perk = Float(attention)
    let bounce = (0.56 + 0.85 * beat) * motion + 0.51 * breath + 0.68 * perk
    let wiggle = rub * sin(time * 17)
    let settle = (1 - up) * (1 - motion) + 1.1 * still
    let hips = V(
      dog ? -21 - 5 * hold : -5.5, 13.84 + 0.64 * bounce + 2.8 * rub + 1.35 * wiggle - 1.3 * settle,
      1.9 * wiggle)
    let chest = V(dog ? 15 + 5 * hold : 9, 14.55 + bounce - 1.2 * settle, 0)
    let middle = (hips + chest) * 0.5 + V(0, -1.3 + 0.75 * motion * sin(phase * 2 - 1.3), 0)
    var parts = [Bone]()
    parts.reserveCapacity(26)
    func link(_ a: V, _ r: Float, _ b: V, _ s: Float) {
      parts.append(Bone(start: F4(a, r), end: F4(b, s)))
    }
    // Diagonal pairs. The planted paw travels backwards with respect to
    // the shoulder at ground speed. The airborne paw returns in an arc.
    for (i, root) in [hips, chest].enumerated() {
      for side: Float in [-1, 1] {
        // Do not multiply the whole distance by a changing yaw during a turn.
        let direction: Float = !dog && erase > 0.2 ? -1 : 1
        let k = direction * phase / (2 * Float.pi) + (side > 0 ? 0 : 0.5) + (i == 0 ? 0.48 : 0)
        let u = k - floor(k)
        let support: Float = 0.39
        let v = max(0, (u - support) / (1 - support))
        let reach = (dog ? 36 as Float : 32) * support * 0.5
        let run = u < support ? 1 - 2 * u / support : -cos(v * Float.pi)
        let step = sin(v * Float.pi)
        let fore: Float = i == 0 ? -1 : 1
        var foot = V(
          root.x + side * 2.83 + fore * 0.6 + reach * run * motion,
          2.85 + 3.28 * step * motion, side * 4.95)
        if i == 1 && side > 0 {
          let lift = Float(paw)
          foot += V(4.4 * lift, lift * (6.1 + 1.05 * sin(time * 14)), lift * 0.53)
        }
        let x = center + size * Double(foot.x * cos(yaw) - foot.z * sin(yaw))
        foot.y += Float(min(6.5, max(-6.5, (ridge.rise(at: x) - ridge.rise(at: center)) / size)))
        let shoulder = root + V(side * 0.5, -0.3, side * 4.65)
        let knee = shoulder * 0.46 + foot * 0.54 + V(-fore * (1.15 + step * 1.65 * motion), 0, 0)
        link(shoulder, 4.15, knee, 3.13)
        link(knee, 3.13, foot, 2.8)
        link(foot, 2.8, foot + V(2.1, -0.25 + step * run * motion, 0), 2.45)
      }
    }
    link(hips, 8.34, middle, 7.35)
    link(middle, 7.35, chest, 8.23)
    // The body walks in profile while the head looks a little towards us.
    // Both eyes and the whole smile live on that one turned skull.
    let look = cos(yaw) * ((dog ? 0.54 : 0.60) + 0.22 * perk)
    let pitch: Float
    let nose: V
    if dog {
      let dip = 4.6 * sin(yaw) * (1 - up)
      nose = V(
        39 + 5 * hold,
        23.1 - dip - 10 * still + 13.5 * up + (1 - up) * (bounce * 0.85 + breath), 0)
      pitch =
        0.14 - 0.061 * dip - 0.12 * still + 0.45 * up + 0.10 * hold - 0.042 * bounce + 0.045
        * breath + 0.084 * perk
    } else {
      pitch = mix(0.22 + 0.05 * sin(time * 2.1) - 0.1 * still, 0.86, rub)
      let level = 21.2 - 6 * still + 0.50 * bounce - 0.6 * up + 0.55 * breath + 0.76 * perk
      nose = V(24, mix(level + Self.foxMuzzle * sin(pitch), 37.7, rub), 0)
    }
    let reach = dog ? Self.dogMuzzle : Self.foxMuzzle
    let aim = V(cos(look) * cos(pitch), sin(pitch), sin(look) * cos(pitch))
    let muzzle = nose + V(0, 0, reach * aim.z * 0.72)
    let head = muzzle - reach * aim
    let frame = Skull(aim)
    link(chest, 7.95, head, dog ? 7.3 : 8.15)
    link(head, dog ? 10.1 : 9.3, muzzle, dog ? 3.4 : 2.3)
    // Seven tail joints. The tip is a boundary condition for both tools.
    let a: V
    let b: V
    let end: V
    if dog {
      end = V(
        -39 - 5 * hold + (1 - rub) * (1.65 * sin(time * 5.3) + motion * 1.55 * swing),
        25.4 - 5 * still + 9.6 * rub + (1 - rub)
          * (1.5 * sin(time * 5.3) + 1.85 * motion * sin(phase - 1.2) + 3.5 * perk * sin(time * 16)),
        0
      )
      a = hips + V(-13, -1.6 + wiggle * 1.25, 0)
      b = end + V(0.8 - 2.1 * wiggle, -11, 0)
    } else {
      end = V(
        -19 - 4 * hold + (1 - up) * (-3 + 2.5 * sin(time * 2.7)),
        37.6 - 7.0 * still + 1.15 * up - 9 * rub, 0)
      a = hips + V(-18, -2.4, 0)
      b = end + V(-14 - 2 * hold - motion * 2 * swing, -12 + 1.8 * breath, 0)
    }
    func curve(_ u: Float) -> V {
      let v: Float = 1 - u
      let p = hips * (v * v * v) + a * (3 * v * v * u)
      let q = b * (3 * u * u * v) + end * (u * u * u)
      return p + q
    }
    let radii: [Float] =
      dog ? [7.8, 7, 6, 5.5, 5.3, 5.15, 5.12, 5] : [5.1, 6.7, 9.05, 10.1, 9.1, 7.1, 4.2, 1.25]
    for i in 0..<7 { link(curve(Float(i) / 7), radii[i], curve(Float(i + 1) / 7), radii[i + 1]) }
    for side: Float in [-1, 1] {
      if dog {
        // Ears are rooted in the skull, then hang from there.
        let base = head + frame * V(-1.4, 4.2, side * (9.8 + 1.4 * still))
        let tuck = still * 4
        let back = -3.1 - tuck - perk * 4.1 - motion * (2.45 + 2.1 * sin(phase - 0.45)) - hold * 2
        let drop =
          -12.4 + tuck + perk * (6.2 + 1.7 * sin(time * 12 + side)) + motion
          * (1.5 + 1.7 * sin(2 * phase - 1.8))
        let out = side * (5.4 + 1.6 * perk + 3 * still)
        link(
          base, 4.2,
          base + V(back * cos(look) - out * sin(look), drop, back * sin(look) + out * cos(look)),
          6.5)
      } else {
        let flick = side * 0.7 * sin(time * 3) + perk * (2 * side + 0.97 * sin(time * 13))
        link(
          head + frame * V(-1.6, 6.1, side * 5.1), 4.9,
          head + frame
            * V(-3.2 - 3.4 * rub - 1.4 * still + flick, 14.8 - 2.6 * rub - 0.7 * perk, side * 7.9),
          0.95)
      }
    }
    return parts
  }
}

/// What the face shader needs, already in skull space.
struct Face {
  var forward, up, side: F4
  var mood: F4  // open mouth, nap, happy squint, look at us
  var ears: (F4, F4, F4, F4)
  var folds: (F4, F4)
  init(_ pose: Pose, _ bones: [Bone]) {
    func xyz(_ v: F4) -> V { V(v.x, v.y, v.z) }
    let dog = pose.artist == .pencil
    let head = xyz(bones[15].start)
    let f = Skull(xyz(bones[15].end) - head)
    func local(_ p: F4) -> F4 {
      let d = xyz(p) - head
      return F4(simd_dot(d, f.forward), simd_dot(d, f.up), simd_dot(d, f.side), p.w)
    }
    // Which way each ear opens, square to its own axis.
    func fold(_ a: F4, _ b: F4, _ side: Float) -> F4 {
      let axis = simd_normalize(xyz(b) - xyz(a))
      let open = dog ? V(0, 0, 1) : V(0.74, 0, 0.67 * side)
      return F4(simd_normalize(open - axis * simd_dot(open, axis)), 0)
    }
    forward = F4(f.forward, 0)
    up = F4(f.up, 0)
    side = F4(f.side, 0)
    let nap = Float(pose.still)
    mood = F4(
      dog ? (0.52 + 0.48 * Float(pose.stretch)) * (1 - nap) : 0, nap, Float(pose.squint),
      max(Float(pose.glance), 0.8 * abs(sin(pose.yaw))))
    ears = (
      local(bones[23].start), local(bones[23].end), local(bones[24].start), local(bones[24].end)
    )
    folds = (fold(ears.0, ears.1, -1), fold(ears.2, ears.3, 1))
  }
}

/// The axes of a head: towards the nose, out of the crown and across the ears.
struct Skull {
  let forward, up, side: V
  init(_ aim: V) {
    forward = simd_normalize(aim)
    up = simd_normalize(V(0, 1, 0) - forward * forward.y)
    side = simd_cross(forward, up)
  }
  static func * (f: Skull, v: V) -> V { f.forward * v.x + f.up * v.y + f.side * v.z }
}
