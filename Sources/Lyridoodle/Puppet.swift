import Foundation
import simd

/// One posed animal: the joints, and a face that belongs to its skull.
///
/// He is a pencil. Low, long and earnest, he leans his whole body into a word.
/// She is a brush. Upright and light on her feet, she lets the tail do the work.
struct Puppet {
  private(set) var bones = [Bone]()
  private(set) var face = Face()
  private let pose: Pose
  private let still, motion, up, hold, rub, perk, phase, time, breath, front: Float

  init(_ pose: Pose) {
    self.pose = pose
    still = Float(pose.still)
    motion = Float(pose.stride)
    up = Float(pose.writing)
    hold = Float(pose.stretch)
    rub = Float(pose.erase)
    perk = Float(pose.attention)
    phase = pose.phase
    time = pose.time
    breath = sin(time * mix(3.1, 2.1, still)) * (1 - motion)
    front = cos(pose.yaw)
    bones.reserveCapacity(25)
    if pose.artist == .pencil { dachshund() } else { vixen() }
    face.ears = ears
  }

  // MARK: The pencil

  private mutating func dachshund() {
    let beat = -cos(2 * phase - 0.6)
    let wiggle = rub * sin(time * 17)
    // Shoulders and rump take turns, so the long back rolls like a wave.
    let hips = V(
      mix(-17.4 - 3.5 * hold - 5 * rub, -13.5, still),
      mix(
        11.65 + 0.72 * motion * sin(2 * phase + 1.1) + 0.3 * breath + 3.4 * rub + 1.2 * wiggle,
        6.9 + 0.35 * breath, still),
      2.1 * wiggle + 0.9 * motion * sin(phase))
    let chest = V(
      mix(12.5 + 4.5 * hold, 11, still),
      mix(
        12.8 + 0.85 * motion * beat + 0.45 * breath + 0.9 * perk + 1.5 * up + 1.2 * hold
          - 2.6 * rub, 7.1 + 0.55 * breath, still), -0.7 * motion * sin(phase))
    let middle =
      (hips + chest) * 0.5
      + V(0, mix(-1.2 - 0.35 * hold + 0.7 * motion * sin(2 * phase - 0.7), 0.3, still), 0)
    for (i, root) in [hips, chest].enumerated() {
      for side: Float in [-1, 1] {
        let fore: Float = i == 0 ? -1 : 1
        let (run, step) = stride(side, i, cycle: 36)
        var foot = V(
          root.x + side * 2.54 + (i == 0 ? -1 : 2.6) + run * motion - 2 * fore * rub,
          2.85 + 3.7 * step * motion, side * 5.3)
        if i == 1 { foot.x += 1.4 * hold }
        if i == 1 && side > 0 { wave(&foot, V(6.4, 7.6, 1.4)) }
        // Flat out: arms ahead as a pillow, back legs like a frog.
        let sprawl = V(
          i == 0 ? root.x - 8.5 : root.x + 13.5 + side * 1.5, 2.8, side * (i == 0 ? 7.6 : 4.4))
        foot = mix(foot, sprawl, still)
        plant(&foot)
        let shoulder = root + V(i == 0 ? -0.5 : 1, mix(-0.6, -1.5, still), side * 3.7)
        let knee = mix(shoulder, foot, 0.52) + V(-fore * (0.7 + step * 1.5 * motion), 0, side * 0.4)
        leg(shoulder, 5.0, knee, 3.35, foot, 2.7, curl: step * run / 7 * motion)
      }
    }
    link(hips, 7.6, middle, 7.18)
    link(middle, 7.18, chest, 7.75)

    // Every few bars he checks that you are still listening.
    let peek = pulse(every: 7.4, at: 4.1, for: 1.25) * motion * (1 - hold) * (1 - rub)
    // With the pencil planted the cheek can only rotate so far. Lead
    // a look with the eyes, then bank the head around the fixed nib.
    let interest = max(perk, 0.82 * peek)
    let glance = mix(0.59, 0.29 - 0.17 * hold, up) * interest
    let look = front * (0.77 - 0.082 * up + glance + 0.038 * sin(time * 1.3) - 0.10 * still)
    let dip = 5.2 * sin(pose.yaw) * (1 - up)
    let nose = V(
      mix(39 + 5 * hold, 32.5, still),
      mix(
        mix(21.8 + 0.8 * motion * beat + 0.7 * breath + 1.4 * perk - dip, 36.5, up),
        8.0 + 0.3 * breath, still), 0)
    let pitch = mix(
      mix(0.035 - 0.045 * dip + 0.07 * perk, 0.645 + 0.16 * hold + 0.024 * motion * beat, up),
      -0.13 + 0.012 * breath, still)
    let tilt = front * (0.28 * perk * (1 - up * 0.22) + 0.10 * still + 0.04 * motion * sin(phase))
    let (head, frame) = skull(nose, pitch, look, tilt, reach: Pose.dogMuzzle)
    link(chest + V(1.5, 0.8, 0), 7.5, head + frame * V(-4.6, -1.25, 0), 6.6)
    link(head, 12.0, nose + V(0, 0, head.z + Pose.dogMuzzle * frame.forward.z), 3.5)

    // A thin tail with a fat rubber on it. The weight arrives late.
    let wag = (1 - rub) * (1 - still)
    let swing = sin(time * mix(7.5, 15, perk)) * (1 - 0.35 * motion)
    let end = V(
      mix(
        mix(
          -31.45 - 3 * hold + 1.5 * motion * sin(phase - 0.9) + 1.6 * perk * swing, -39 - 5 * hold,
          rub),
        -27, still),
      mix(
        mix(27.8 + 1.6 * motion * sin(2 * phase - 1.7) + 0.6 * breath + 2.2 * perk, 35.4, rub),
        11.4,
        still), wag * (2.6 + 2.6 * perk) * swing)
    tail(
      hips + V(-3.5, 1.4, 0),
      hips + V(mix(-11.7, -15, still), mix(1.5, -1.5, still) + wiggle, 0),
      end + V(mix(0.2 + 0.4 * swing, 5.5, still), mix(-14, -7.5, still), -wag * 2.2 * swing), end,
      [5.0, 4.0, 3.3, 3.0, 2.95, 3.0, 3.1, 4.6])

    // Ears hang from the skull and answer every step a little too late.
    let flop = motion * sin(2 * phase - 1.9)
    for side: Float in [-1, 1] {
      let root = V(1.15, 7.4, side * 10.8)
      let lifted = max(0, flop) * 0.40 + 0.34 * perk + 0.12 * perk * sin(time * 11 + side)
      let hang =
        V(0, -1, 0) + frame.side * side * (0.47 + 0.68 * lifted + 0.48 * still)
        - frame.forward * (-0.04 + 0.06 * motion + 0.09 * flop + 0.09 * hold - 0.15 * still)
      let axis = simd_normalize(frame.local(hang))
      let lag = motion * sin(2 * phase - 2.8)
      ear(
        root, axis, length: mix(19.8, 16.8, still), open: V(0.28, 0.08, side),
        bend: V(
          -0.6 - 1.2 * lag - 0.5 * hold, 1.4 * perk + 0.86 * lag, side * (-2.55 + 1.6 * lifted)))
      let base = head + frame * root
      link(base, 2.4, base + frame * (axis * 15), 3)
    }

    let pant = motion * (0.5 + 0.5 * sin(2 * phase - 1.2))
    let awake = 1 - still
    face = Face(
      pose, frame,
      jaw: awake * (1 - rub)
        * (0.045 + 0.32 * motion + 0.13 * pant + 0.90 * hold + 0.57 * perk * (1 - hold)),
      open: (1.4, -1.4), meet: mix(0.08, -0.22, still), joy: hold,
      brows: (0.65 * perk + 0.4 * hold, 0.22 * perk + 0.4 * hold),
      gaze: V(0.92, 0.42 + 0.3 * up, 0.35), us: max(peek, Float(pose.glance)))
  }

  // MARK: The brush

  private mutating func vixen() {
    let beat = -cos(2 * phase - 0.6)
    let lift = 1 - still
    // A straight back and a quiet head. All the rhythm is in her hips.
    let hips = V(
      mix(-7.5 - 1.5 * rub, -6, still),
      mix(13.7 + 0.9 * motion * beat + 0.25 * breath + 2.2 * rub + 1.1 * hold, 7.0, still),
      1.5 * motion * sin(phase + 0.3))
    let chest = V(
      mix(5.0 + 1.5 * rub, 5, still),
      mix(
        15.2 + 0.6 * motion * sin(2 * phase - 1.3) + 0.45 * breath + 0.8 * perk + 1.6 * hold
          + 1.6 * rub, 7.2 + 0.5 * breath, still), -0.8 * motion * sin(phase))
    let middle = (hips + chest) * 0.5 + V(0, mix(0.35, 0.9, still), 0)
    for (i, root) in [hips, chest].enumerated() {
      for side: Float in [-1, 1] {
        let fore: Float = i == 0 ? -1 : 1
        let (run, step) = stride(side, i, cycle: 32)
        // A fox puts one foot in front of the other, almost on a line.
        var foot = V(
          root.x + side * 2.18 + (i == 0 ? -0.6 : 1.4) + run * motion,
          2.6 + 3.9 * step * motion, side * mix(4.65, 3.55, motion))
        if i == 1 && side > 0 { wave(&foot, V(5.6, 9.2, 1.6)) }
        foot = mix(foot, V(root.x + (i == 0 ? 3 : 5.5), 2.6, side * 4.6), still)
        plant(&foot)
        let shoulder = root + V(0, mix(-1.4, -0.6, still), side * 2.9)
        let knee =
          mix(shoulder, foot, 0.5)
          + V(-fore * (i == 0 ? 1.7 : 0.7) - fore * step * 1.9 * motion, 0.2, side * 0.3)
        leg(shoulder, i == 0 ? 4.7 : 3.7, knee, 2.45, foot, 2.05, curl: step * run / 6 * motion)
      }
    }
    link(hips, 7.3, middle, 6.6)
    link(middle, 6.6, chest, 7.15)

    // She turns to us with a look, and keeps an eye on her own brushwork.
    let peek = pulse(every: 6.3, at: 3.2, for: 1.5) * (1 - rub) * lift * (0.35 + 0.65 * motion)
    let look =
      front
      * mix(mix(0.825 + 0.49 * perk + 0.48 * peek + 0.04 * sin(time * 1.1), 0.64, rub), 1.02, still)
    let pitch = mix(
      mix(0.018 + 0.03 * sin(time * 2.1) + 0.07 * perk + 0.14 * hold, 1.01, rub), -0.13, still)
    let level =
      mix(
        20.1 - 0.92 * up + 0.30 * motion * beat + 0.5 * breath + 0.3 * perk, 10.8 + 0.4 * breath,
        still)
    let muzzle = Pose.foxMuzzle
    let nose = V(
      mix(24, 15.5, still), mix(level + muzzle * sin(pitch), 37.7, rub), 0)
    let tilt =
      front * (-0.10 * perk - 0.13 * peek + 0.05 * motion * sin(phase - 0.6) - 0.16 * still)
    let (head, frame) = skull(nose, pitch, look, tilt, reach: muzzle)
    link(chest + V(1, 1, 0), 5.6, head + frame * V(-3, -1.9, 0), 5.2)
    link(head, 10.7, nose + V(0, 0, head.z + muzzle * frame.forward.z), 2.3)

    // The tail floats, swells and ends in a wet point.
    let sweep = sin(time * 2.4) * (1 - up)
    let rise = V(
      -19 - 4 * hold + (1 - up) * (-4 + 2.4 * sweep) * lift,
      37.6 + 1.15 * up - 9 * rub - (1 - up) * (1 - rub) * (1 + 0.8 * sweep), 0)
    let end = mix(rise, V(13.5, 4.6, 12.6), still)
    let sway = motion * sin(phase - 1.1)
    let a = hips + mix(V(-18 - 1.5 * hold, -3.1 + 1.2 * sway, -2 * sway), V(-19, 1.5, 3), still)
    let b =
      end
      + mix(
        V(-17.2 - 2 * hold - 1.6 * sway, -11.9 + 1.6 * breath, 2.4 * sway), V(-24, 0.6, 7), still)
    let nap = mix(1, 0.70, still)
    tail(
      hips + V(-2, 1.2, 0), a, b, end,
      [3.3, 5.65 * nap, 8.8 * nap, 10.55 * nap, 10.16 * nap, 7.8 * nap, 4.35, 1.25])

    for side: Float in [-1, 1] {
      // Each ear listens on its own.
      let swivel = 0.35 * pulse(every: 5.1, at: side > 0 ? 1.4 : 3.6, for: 0.7) * lift
      let back = 0.9 * rub + 0.55 * still + 0.35 * hold + 0.10 * motion * sin(2 * phase - 1.4)
      let root = V(-1.0, 5.1, side * 8.14)
      let axis = simd_normalize(
        V(-0.16 - 0.42 * back, 1, side * (0.45 + 0.21 * back + 0.16 * perk + 0.12 * swivel)))
      let length: Float = mix(13.7, 11.9, still)
      ear(
        root, axis, length: length, open: V(0.92 - swivel, 0, side * (0.53 + swivel)),
        bend: V(0.5, 0, -side * 1.3))
      link(head + frame * root, 4.0, head + frame * (root + axis * (length - 0.8)), 0.7)
    }

    let hum = max(0, sin(time * 5)) * hold
    face = Face(
      pose, frame, jaw: lift * (0.36 * hold + 0.10 * hum + 0.12 * perk),
      open: (1.32, -1.4),
      meet: mix(0.34 * Float(pose.squint > 0 ? 1 : 0) - 0.1, -0.36, still), joy: 0.38 * hold,
      brows: (0.8 * hold + 0.3 * perk, 0.8 * hold + 0.9 * perk + 0.5 * peek),
      gaze: mix(V(0.75, 0.30, 0.6), V(-0.55, 0.55, 0.75), peek * up), us: Float(pose.glance))

  }

  // MARK: Joints

  private mutating func link(_ a: V, _ r: Float, _ b: V, _ s: Float) {
    bones.append(Bone(start: F4(a, r), end: F4(b, s)))
  }

  /// Diagonal pairs. The planted paw travels backwards with respect to the
  /// shoulder at ground speed. The airborne paw returns in an arc.
  private func stride(_ side: Float, _ pair: Int, cycle: Float) -> (Float, Float) {
    // Do not multiply the whole distance by a changing yaw during a turn.
    let direction: Float = pose.artist == .brush && rub > 0.2 ? -1 : 1
    let k = direction * phase / (2 * .pi) + (side > 0 ? 0 : 0.5) + (pair == 0 ? 0.48 : 0)
    let u = k - floor(k)
    let support: Float = 0.39
    let v = max(0, (u - support) / (1 - support))
    let run = u < support ? 1 - 2 * u / support : -cos(v * .pi)
    return (cycle * support * 0.5 * run, sin(v * .pi))
  }

  private func wave(_ foot: inout V, _ reach: V) {
    let lift = Float(pose.paw)
    foot += reach * lift + V(0, 1.1 * lift * sin(time * 13), 0)
  }

  /// Paws climb over a magnified Dock icon.
  private func plant(_ foot: inout V) {
    let x = pose.center + pose.size * Double(foot.x * cos(pose.yaw) - foot.z * sin(pose.yaw))
    let rise = (pose.ridge.rise(at: x) - pose.ridge.rise(at: pose.center)) / pose.size
    foot.y += Float(min(6.5, max(-6.5, rise)))
  }

  private mutating func leg(
    _ a: V, _ ra: Float, _ knee: V, _ rk: Float, _ foot: V, _ rf: Float, curl: Float
  ) {
    link(a, ra, knee, rk)
    link(knee, rk, foot, rf)
    let pad: Float = pose.artist == .pencil ? 2.8 : 2.55
    link(foot, pad, foot + V(2.1, -0.05 + curl, 0), pad - 0.35)
  }

  private func skull(_ nose: V, _ pitch: Float, _ look: Float, _ tilt: Float, reach: Float) -> (
    V, Skull
  ) {
    let aim = V(cos(look) * cos(pitch), sin(pitch), sin(look) * cos(pitch))
    let head = nose - reach * aim + V(0, 0, reach * aim.z * 0.72)
    return (head, Skull(aim, tilt: tilt))
  }

  /// Seven joints. The tip is a boundary condition for both tools.
  private mutating func tail(_ s: V, _ a: V, _ b: V, _ end: V, _ radii: [Float]) {
    func curve(_ u: Float) -> V {
      let v = 1 - u
      let p = s * (v * v * v) + a * (3 * v * v * u)
      return p + b * (3 * u * u * v) + end * (u * u * u)
    }
    for i in 0..<7 { link(curve(Float(i) / 7), radii[i], curve(Float(i + 1) / 7), radii[i + 1]) }
  }

  private mutating func ear(_ root: V, _ axis: V, length: Float, open: V, bend: V) {
    let front = simd_normalize(open - axis * simd_dot(open, axis))
    let ear = Face.Ear(
      root: F4(root, length), axis: F4(axis, 0), front: F4(front, 0), bend: F4(bend, 0))
    if root.z < 0 { ears.0 = ear } else { ears.1 = ear }
  }
  private var ears = (Face.Ear(), Face.Ear())

  /// A soft bump that comes round on its own clock.
  private func pulse(every period: Double, at start: Double, for length: Double) -> Float {
    let t = pose.clock.truncatingRemainder(dividingBy: period) - start
    return Float(ease(t / 0.28) * (1 - ease((t - length + 0.34) / 0.34)))
  }
}

/// What the face shader needs, already in skull space.
struct Face {
  struct Ear {
    var root = F4(), axis = F4(), front = F4(), bend = F4()
  }
  var forward = F4(), up = F4(), side = F4()
  var mood = F4()  // jaw, nap, joy, eraser pressure
  var lids = F4()  // upper edge, lower edge, brow on each side
  var gaze = F4()
  var ears = (Ear(), Ear())

  init() {}
  init(
    _ pose: Pose, _ frame: Skull, jaw: Float, open: (Float, Float), meet: Float,
    joy: Float, brows: (Float, Float), gaze: V, us: Float
  ) {
    forward = F4(frame.forward, 0)
    up = F4(frame.up, 0)
    side = F4(frame.side, 0)
    mood = F4(jaw, Float(pose.still), joy, Float(pose.erase))
    // Lids meet low in sleep and high in a smile. A long note shuts his tight.
    let blink = pose.blink * (1 - Float(ease(Double(joy) * 1.6 - 0.35)))
    let (high, low) = open
    lids = F4(
      mix(meet - 0.05, high, blink), mix(meet + 0.05, low, blink), brows.0, brows.1)
    // Look at the word, or straight at you, from whichever way we face.
    let turn = pose.yaw
    var ahead = gaze
    ahead.z *= cos(turn)
    let viewer = V(sin(turn), 0.08, cos(turn))
    let target = frame.local(
      simd_normalize(mix(simd_normalize(ahead), viewer, max(us, 0.8 * abs(sin(turn))))))
    self.gaze = F4(simd_normalize(target), 0)
  }
}
private func mix(_ a: V, _ b: V, _ t: Float) -> V { a + (b - a) * t }
