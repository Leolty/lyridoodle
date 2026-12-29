import Foundation
import simd

/// Points relative to the centre of the animal, y up, positive z towards us.
typealias V = SIMD3<Float>
typealias F4 = SIMD4<Float>
struct Bone {
  var start, end, tint: F4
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

  static func writer(_ cue: Cue, clock: Double) -> Pose {
    let dog = cue.artist == .pencil
    let offset = dog ? -39 - 5 * cue.lift : 19 + 4 * cue.lift
    return Pose(
      artist: cue.artist, center: cue.tip + offset, clock: clock, travel: cue.tip,
      stride: 1 - cue.lift * 0.86, stretch: cue.lift)
  }

  /// Stoop quietly at the left. Rise to full reach before the first word.
  static func partner(_ cue: Cue, score: Score, clock: Double) -> Pose {
    let who = cue.artist.partner
    let dog = who == .pencil
    let ready = ease((cue.time - cue.passEnd + 1.12) / 0.94)
    let home = score.home + (dog ? -39.0 : 19.0)
    let start = cue.oldIndex.map { score.lines[$0].right } ?? home
    let t = cue.oldIndex == nil ? 10 : cue.passAge
    let length = min(4.9, min(0.75 * (cue.passEnd - cue.passStart), max(1.2, (start - home) / 245)))
    let back = unit((t - 0.25) / length)
    let turn = ease(t / 0.25) * (1 - ease((back - 0.88) / 0.12))
    let wipe = ease(t / 0.25) * (1 - ease((back - 0.43) / 0.18))
    let rest = min(1 - ready, ease((back - 0.64) / 0.36))
    let wait = mix(home, dog ? 48 : 32, rest)
    let from = start + (dog ? -39 : 19 - 38 * turn)
    let center = mix(from, wait, back * 0.63 + ease(back) * 0.37)
    let returning = ease(t / 0.25) * (1 - ease((back - 0.84) / 0.16))
    let overlap = 1 - ease((abs(center - writer(cue, clock: clock).center) - 18) / 65)
    let walking = max(returning, sin(.pi * ready))
    return Pose(
      artist: who, center: center, clock: clock, travel: -center,
      writing: max(ready, 1 - ease(t / 0.23)), turn: turn, erase: wipe,
      stride: walking, size: 1 - 0.21 * rest - 0.07 * returning - 0.17 * overlap,
      opacity: (1 - 0.21 * rest - 0.25 * returning) * (1 - 0.90 * overlap))
  }

  var eraser: Double { center + size * (artist == .pencil ? 39 : 19) }

  /// Round tapered bones. The root moves relative to the fixed tip during a note.
  func bones() -> [Bone] {
    var parts = [Bone]()
    parts.reserveCapacity(36)
    let angle = Float(turn) * Float.pi
    let c = cos(angle)
    let s = sin(angle)
    func point(_ p: V, _ r: Float) -> F4 {
      F4(p.x * c - p.z * s, p.y, p.x * s + p.z * c, r)
    }
    func bone(_ a: V, _ r: Float, _ b: V, _ end: Float, _ rgb: Int) {
      let col = F4(Float((rgb >> 16) & 255), Float((rgb >> 8) & 255), Float(rgb & 255), 255) / 255
      parts.append(Bone(start: point(a, r), end: point(b, end), tint: col))
    }
    func ball(_ p: V, _ r: Float, _ rgb: Int) { bone(p, r, p, r, rgb) }
    let dog = artist == .pencil
    let ink = 0x15baff
    let cream = 0xffe9bb
    let dark = 0x401c18
    let paw = 0x763421
    let amber = 0xffb42d
    let chestnut = 0xb75528
    let orange = 0xff812c
    let step = Float(travel) * 2 * Float.pi / (dog ? 30 : 28)
    let motion = Float(stride)
    let up = Float(writing)
    let hold = Float(stretch)
    let time = Float(clock.truncatingRemainder(dividingBy: 600))
    let breathe = sin(time * 3.2) * 0.43
    let bounce = motion * abs(cos(step)) * 1.6 + (1 - motion) * breathe
    let y = 12.0 + bounce - (1 - up) * (1 - motion) * 2.5
    let rear = dog ? -21 - 5 * hold : -5
    let front: Float = dog ? 16 + 5 * hold : 10
    let hip = V(rear, y, 0)
    let chest = V(front, y + 1, 0)
    let blink =
      Float(abs((clock + (dog ? 0 : 1.2)).truncatingRemainder(dividingBy: 3.71) - 2.47)) < 0.065
    func eye(_ p: V) {
      let side: Float = p.z < 0 ? -1 : 1
      if blink {
        bone(p + V(-2, 0, 1), 0.65, p + V(2, 0.5, 1), 0.65, dark)
      } else {
        ball(p, 4.55, 0xfff4dd)
        ball(p + V(0.65, 0.55, side * 1.15), 3.95, 0x321718)
        ball(p + V(-0.18, 2.12, side * 4.53), 1.17, 0xffffff)
      }
    }
    for (i, root) in [hip, chest].enumerated() {
      for side: Float in [-1, 1] {
        let phase = step + (i == 0 ? 0 : Float.pi) + (side < 0 ? Float.pi : 0)
        var foot = V(
          root.x + side * 1.9 + sin(phase) * 4.6 * motion,
          2.55 + max(0, cos(phase)) * motion * 3.8, side * 3.7)
        let footX = center + size * Double(foot.x * c - foot.z * s)
        let slope = (ridge.rise(at: footX) - ridge.rise(at: center)) / size
        foot.y += Float(min(6.5, max(-6.5, slope)))
        let knee = mixPoint(root + V(0, 0, side * 4), foot, 0.55) + V(i == 0 ? 1.5 : -1, 0, 0)
        bone(root + V(0, 0, side * 4), 3.65, knee, 2.9, dog ? chestnut : orange)
        bone(knee, 2.9, foot, 2.45, paw)
        bone(foot, 2.45, foot + V(1.65, -0.16, 0), 2.28, paw)
      }
    }
    bone(hip, 7.7, chest, 8.15, dog ? amber : orange)
    bone(chest, 7.85, chest + V(3, 3, 0), 7.0, cream)
    if dog {
      let head = V(23 + 5 * hold, 19 + up * 8 + bounce * 0.58, 0)
      let nose = V(39 + 5 * hold, 23 + up * 13.5, 0)
      bone(chest, 7.4, head, 10.65, chestnut)
      bone(head + V(2, -2.3, 0), 8.6, nose, 2.55, cream)
      ball(nose, 3.55, ink)
      for side: Float in [-1, 1] {
        let ear = head + V(-6.6, 2.5, side * 6.55)
        let flap = ear + V(-4.4 + sin(step - 0.6) * 1.8 * motion, -10.3 + bounce, side * 1.8)
        bone(ear, 4.65, flap, 5.7, 0x80351e)
        eye(head + V(3.7, 1.95, side * 8.4))
      }
      let cap = V(-39 - 5 * hold, 25 + Float(erase) * 13.15 + sin(time * 6) * up * 1.6, 0)
      let bend = V(rear - 10, y + 2, 0)
      bone(hip, 6.1, bend, 5.1, amber)
      bone(bend, 5.1, cap, 4.35, amber)
      bone(mixPoint(bend, cap, 0.47), 4.98, mixPoint(bend, cap, 0.69), 4.86, 0xe4d7c8)
      bone(mixPoint(bend, cap, 0.85), 4.68, cap, 4.5, 0xff7896)
    } else {
      let head = V(13.2, 20.2 + up * 1.5 + bounce * 0.5, 0)
      for side: Float in [-1, 1] {
        let ear = head + V(side * 5, 5, side * 3.3)
        bone(ear, 5.15, ear + V(-1.8, 9, 0), 1.15, 0x743025)
        bone(ear + V(0, 0, 2), 3.22, ear + V(-1.6, 6, 2.2), 0.8, 0xffb061)
      }
      ball(head, 10.2, orange)
      let muzzle = head + V(10, 1, 0)
      bone(head + V(1, -3, 0), 7.4, muzzle, 3.4, cream)
      ball(muzzle + V(1.55, 1.7, 0), 2.15, dark)
      for side: Float in [-1, 1] { eye(head + V(3.5, 1.05, side * 8.3)) }
      let curl = V(-20 - 3 * hold, 17 + bounce, 0)
      let mid = V(-23 - 4 * hold - 2 * sin(time * 3) * Float(erase), 26 + bounce * 0.35, 0)
      let tip = V(-19 - 4 * hold, 33 + max(up * 5.2, Float(erase) * 8.1), 0)
      bone(hip, 5.9, curl, 8.5, 0xe96222)
      bone(curl, 8.5, mid, 7.6, orange)
      bone(mid, 7.65, tip, 1.45, cream)
      bone(mixPoint(mid, tip, 0.65), 5.22, tip, 1.85, ink)
    }
    return parts
  }
}

private func mixPoint(_ a: V, _ b: V, _ t: Float) -> V { a + (b - a) * t }
