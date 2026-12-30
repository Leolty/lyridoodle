import Foundation
import simd

/// One posed animal: the joints, and a face that belongs to its skull.
///
/// Both are short, soft and heavy. He is a long low pencil who leans his whole
/// body into a word. She holds still from the shoulders and paints with her tail.
struct Puppet {
  private(set) var bones = [Bone]()
  private(set) var face = Face()
  /// How near to us the working tool is. The camera tilts around this depth,
  /// so tipping the view never lifts a tool off its word.
  private(set) var pivot: Float = 0
  private let pose: Pose
  private let still, motion, up, hold, rub, perk, phase, time, breath, front, pivoting: Float

  init(_ pose: Pose) {
    self.pose = pose
    still = Float(pose.still)
    motion = Float(pose.stride)
    up = Float(pose.writing)
    hold = Float(pose.stretch)
    rub = Float(pose.erase)
    perk = Float(pose.attention)
    phase = pose.phase
    time = pose.sheet ? 0 : pose.time
    breath = pose.sheet ? 0 : sin(time * mix(3.1, 2.1, still)) * (1 - motion)
    front = pose.sheet ? Float(pose.glance) : cos(pose.yaw) / cos(pose.quarter)
    pivoting = sin(Float(pose.turn) * .pi)
    bones.reserveCapacity(25)
    if pose.artist == .pencil { dachshund() } else { vixen() }
    face.ears = ears
    face.level = F4(
      simd_normalize(V(0, 1, 0) + V(sin(pose.yaw), 0, cos(pose.yaw)) * Pose.tilt), 0)
    let rubbing = pose.artist == .pencil ? bones[22].end : bones[15].end
    let writing = pose.artist == .pencil ? bones[15].end : bones[22].end
    pivot = mix(pose.depth(writing) * up, pose.depth(rubbing), rub)
    settle()
  }

  /// Seen from above, a body further away than its tool would hover. Lower it
  /// until the paws stand on the Dock. Neck and tail give, the tools stay put.
  private mutating func settle() {
    let floor = pose.floor(pivot)
    let (head, brush) = pose.artist == .pencil ? (up * (1 - rub), rub) : (rub, up * (1 - rub))
    func drop(_ joint: inout F4, _ held: Float) { joint.y += floor * (1 - held) }
    for i in 0..<14 {
      drop(&bones[i].start, 0)
      drop(&bones[i].end, 0)
    }
    drop(&bones[14].start, 0)
    drop(&bones[14].end, head)
    for i in [15, 23, 24] {
      drop(&bones[i].start, head)
      drop(&bones[i].end, head)
    }
    for i in 16..<23 {
      drop(&bones[i].start, brush * Float(i - 16) / 7)
      drop(&bones[i].end, brush * Float(i - 15) / 7)
    }
  }

  /// The joint that lands on a given point of the Dock, at a given depth.
  private func reach(_ x: Double, _ z: Float = 0) -> Float {
    (Float(x) + z * sin(pose.quarter)) / cos(pose.quarter)
  }

  // MARK: The pencil

  private mutating func dachshund() {
    let beat = -cos(2 * phase - 0.6)
    let wiggle = rub * sin(time * 17)
    // Shoulders and rump take turns, so the long back rolls like a wave.
    let hips = V(
      mix(-10.03 - 2.4 * hold - 6 * rub, -9.5, still),
      mix(
        10.17 + 0.62 * motion * sin(2 * phase + 1.1) + 0.3 * breath + 2.6 * rub + 0.9 * wiggle,
        6.5 + 0.35 * breath, still),
      1.7 * wiggle + 0.8 * motion * sin(phase))
    let chest = V(
      mix(8.21 + 3.4 * up + 2.6 * hold - 2.0 * rub, 9.5, still),
      mix(
        11.29 + 0.72 * motion * beat + 0.35 * breath + 0.7 * perk + 1.9 * up + 0.9 * hold
          - 1.2 * rub, 7.6 + 0.5 * breath, still), -0.6 * motion * sin(phase))
    let middle =
      (hips + chest) * 0.5
      + V(0, mix(-1.0 - 0.3 * hold + 0.6 * motion * sin(2 * phase - 0.7), 0.2, still), 0)
    for (i, root) in [hips, chest].enumerated() {
      for side: Float in [-1, 1] {
        let fore: Float = i == 0 ? -1 : 1
        let (run, step) = stride(side, i)
        // Stagger the paws in depth. In the standing pose the near leg
        // takes the weight and the other peeks out behind the shoulder.
        let stance = mix(-1.13 * front, 0.55, motion)
        var foot = V(
          root.x + side * stance + (i == 0 ? -3.29 : 2.14) + run * motion
            - 1.2 * fore * rub, Self.pad + 3.4 * step * motion, side * 4.74)
        if i == 1 { foot.x += 1.0 * hold }
        if i == 1 && side > 0 { wave(&foot, V(5.0, 6.4, 1.6)) }
        // Flat out: arms ahead as a pillow, back legs like a frog.
        let sprawl = V(
          i == 0 ? root.x - 5.5 : root.x + 11.0 + side * 1.2, Self.pad, side * (i == 0 ? 8.2 : 5.2))
        foot = mix(foot, sprawl, still)
        plant(&foot)
        let shoulder = root + V(i == 0 ? -0.4 : 0.4, mix(-1.4, -1.0, still), side * 5.38)
        let knee = mix(shoulder, foot, 0.55) + V(-fore * (0.58 + step * 1.3 * motion), 0, side * 0.35)
        leg(shoulder, 4.45, knee, 2.66, foot, 2.28, curl: step * run / 5 * motion)
      }
    }
    link(hips, 5.32, middle, 6.5)
    link(middle, 6.5, chest, 7.21)

    let awake = 1 - still
    // Every few bars he checks that you are still listening.
    let peek = pulse(every: 7.4, at: 4.1, for: 1.25) * motion * (1 - hold) * (1 - rub)
    // With the pencil planted the cheek can only rotate so far. Lead
    // a look with the eyes, then bank the head around the fixed nib.
    let interest = max(perk, 0.82 * peek)
    let glance = mix(0.52, 0.24 - 0.14 * hold, up) * interest
    let look = front * (0.546 + 0.05 * up + glance + 0.035 * sin(time * 1.3) - 0.06 * still)
    let dip = 1.6 * pivoting * (1 - up)
    let pitch = mix(
      mix(0.069 + 0.02 * perk - 0.02 * dip, 0.52 + 0.11 * hold + 0.022 * motion * beat, up),
      -0.03 + 0.012 * breath, still)
    // A slight cant keeps both eyes in view above the long muzzle.
    let listening = mix(0.16, 0.17, up) + 0.19 * perk * (1 - up * 0.22)
    let tilt = front * (mix(listening, 0.13, still) + 0.035 * motion * sin(phase))
    let frame = Skull(aim(pitch, look), tilt: tilt)
    let flex = (0.67 + 0.09 * hold) * up * awake
    let muzzle = frame * Self.muzzle(.pencil, flex: flex)
    let ball = Self.tip(.pencil, pitch: pitch)
    let level = 28.11 + 0.65 * motion * beat + 0.6 * breath + 0.9 * perk - dip - 4.2 * rub
    let depth = muzzle.z * 0.55
    let nose = V(
      mix(
        mix(10.56 + muzzle.x - 5 * rub, reach(Pose.nib(.pencil) + 5 * Double(hold), depth), up),
        15.5 + muzzle.x, still),
      mix(mix(level + muzzle.y, 40 - ball, up), 11.6 + muzzle.y + 0.3 * breath, still), depth)
    let head = nose - muzzle
    link(chest + V(1.55, 0.95, 0), 7.31, head + frame * V(-0.8, -3.4, 0), 5.2)
    link(head, 10.2, nose, ball)

    // A thick tail with a rubber on it. The weight arrives late.
    let wag = pose.sheet ? 0 : (1 - rub) * (1 - still)
    let swing = sin(time * mix(7.5, 15, perk)) * (1 - 0.35 * motion)
    let end = V(
      mix(
        mix(
          -21.63 - 2.2 * hold + 0.9 * motion * sin(phase - 0.9) + 0.7 * perk * swing,
          -reach(Pose.rubber(.pencil)) - 4 * hold, rub),
        -22.5, still),
      mix(
        mix(23.86 + 1.1 * motion * sin(2 * phase - 1.7) + 0.5 * breath + 1.2 * perk, 40 - Self.cap,
          rub), 12.6 + 0.3 * breath, still), wag * (1.4 + 1.6 * perk) * swing)
    tail(
      hips + V(1.0, 0.7, 0),
      hips + V(mix(mix(-11.73, -8.5, rub), -8.5, still), mix(-0.83, -1.4, still) + wiggle, 0),
      end + V(mix(mix(5.19, 0.6, rub), 3.5, still), mix(mix(-6.76, -11.3, rub), -7.0, still), -wag * swing), end,
      [5.05, 4.01, 4.25, 4.1, 4.05, 4.0, 3.6, Self.cap])

    // Ears hang from the skull and answer every step a little too late.
    let flop = motion * sin(2 * phase - 1.9)
    for side: Float in [-1, 1] {
      let root = V(10.1, 10.4, side * 63.21)
      let lifted = max(0, flop) * 0.34 + 0.26 * perk + 0.10 * perk * sin(time * 11 + side)
      let hang =
        V(0, 0.45 * still - 1, 0) + frame.side * side * (0.17 + 0.54 * lifted + 1.10 * still)
        - frame.forward * (0.05 * motion + 0.10 * flop + 0.10 * hold - 0.08 - 0.10 * still)
      let axis = simd_normalize(frame.local(hang))
      let lag = motion * sin(2 * phase - 2.8)
      ear(
        root, axis, length: 75.1, open: V(0.24, 0.05, side),
        bend: V(-4 * lag - 3 * hold, 6 * perk + 5 * lag, side * (8 * lifted - 1)))
      let base = head + frame * (root * Self.unit(.pencil))
      link(base, 3.8, base + frame * (axis * 75.1 * Self.unit(.pencil)), 6.7)
    }

    let pant = motion * (0.5 + 0.5 * sin(2 * phase - 1.2))
    face = Face(
      pose, frame,
      jaw: awake * (1 - 0.55 * rub)
        * min(1.25, 0.94 + 0.06 * pant - 0.10 * motion + 0.36 * hold + 0.12 * perk),
      flex: flex, meet: 0.06, joy: hold, brows: (0.5 * perk + 0.5 * hold, 0.9 * perk + 0.5 * hold),
      gaze: V(0.95, 0.10 + 0.25 * up, 0.18), us: max(peek, Float(pose.glance)))
  }

  // MARK: The brush

  private mutating func vixen() {
    let beat = -cos(2 * phase - 0.6)
    let lift = 1 - still
    // She rocks back onto her hind feet to dust the line. Her shoulders
    // follow the nose up and the front paws curl under her chest.
    let reachUp = rub * (1 - still)
    let hips = V(
      mix(-8.65 + 6.2 * reachUp, -7, still),
      mix(9.19 + 0.75 * motion * beat + 0.25 * breath + 3.35 * reachUp + 0.9 * hold, 6.3, still),
      1.2 * motion * sin(phase + 0.3))
    let chest = V(
      mix(5.72 + 8.15 * reachUp, 5.5, still),
      mix(
        9.68 + 0.5 * motion * sin(2 * phase - 1.3) + 0.4 * breath + 0.6 * perk + 1.3 * hold
          + 8.75 * reachUp, 7.0 + 0.45 * breath, still), -0.7 * motion * sin(phase))
    let middle = (hips + chest) * 0.5 + V(1.1 * reachUp, mix(-0.8 - 0.66 * reachUp, 0.8, still), 0)
    for (i, root) in [hips, chest].enumerated() {
      for side: Float in [-1, 1] {
        let fore: Float = i == 0 ? -1 : 1
        let (run, step) = stride(side, i)
        // A fox puts one foot in front of the other, almost on a line.
        let stance = mix(-1.19 * front, 0.44, motion)
        var foot = V(
          root.x + side * stance + (i == 0 ? -4.44 : 1.17) + run * motion,
          Self.pad + 3.5 * step * motion, side * mix(4.45, 4.5, motion))
        if i == 1 {
          let curl = root + V(4.25 - side * 0.65, -7.75 + side * 0.88 + 0.5 * sin(phase), side * 4.25)
          foot = mix(foot, curl, reachUp)
          if side > 0 { wave(&foot, V(4.8, 7.4, 1.8)) }
        } else {
          foot.x += 6.2 * reachUp
        }
        foot = mix(foot, V(root.x + (i == 0 ? 3 : 8.0), Self.pad, side * 5.0), still)
        plant(&foot)
        let shoulder = root + V(i == 0 ? -0.8 : 0, mix(-1.0, -0.6, still), side * 5.21)
        let knee =
          mix(shoulder, foot, 0.55)
          + V(-fore * (i == 0 ? 0.5 : 0) - fore * step * 1.6 * motion + 2.6 * reachUp, 0, side * 0.2)
        leg(shoulder, i == 0 ? 3.91 : 3.71, knee, 2.61, foot, 2.15,
          curl: i == 1 ? mix(step * run / 5 * motion, -1.65, reachUp) : step * run / 5 * motion)
      }
    }
    link(hips, 5.6, middle, 5.44)
    link(middle, 5.44, chest, 6.13)

    // She turns to us with a look, and keeps an eye on her own brushwork.
    let peek = pulse(every: 6.3, at: 3.2, for: 1.5) * (1 - rub) * lift * (0.35 + 0.65 * motion)
    let look =
      front
      * mix(mix(0.665 + 0.26 * perk + 0.28 * peek + 0.03 * sin(time * 1.1), 0.51, rub), 0.72, still)
    let pitch = mix(
      mix(
        (pose.sheet ? 0 : 0.069 + 0.022 * sin(time * 2.1)) + 0.05 * perk + 0.12 * hold - 0.03 * up, 0.75,
        rub), -0.05, still)
    let tilt =
      front * (0.105 * lift * (1 - rub) - 0.10 * perk - 0.12 * peek
        + 0.04 * motion * sin(phase - 0.6) - 0.16 * still)
    let frame = Skull(aim(pitch, look), tilt: tilt)
    let flex = 0.88 * rub
    let muzzle = frame * Self.muzzle(.brush, flex: flex)
    let button = Self.tip(.brush, pitch: pitch)
    let level = 24.21 - 2.2 * up - 1.1 * hold + 0.28 * motion * beat + 0.45 * breath + 0.3 * perk * (1 - up)
    let depth = muzzle.z * 0.55
    let nose = V(
      mix(mix(7.51 + muzzle.x, reach(Pose.rubber(.brush), depth), rub), 11.0 + muzzle.x, still),
      mix(mix(level + muzzle.y, 40 - button, rub), 10.4 + muzzle.y + 0.35 * breath, still),
      depth)
    let head = nose - muzzle
    link(chest + V(1.3, 1.0, 0), 5.45, head + frame * V(-0.6, -2.8, 0), 4.85)
    link(head, 8.4, nose, button)

    // The tail stands like a loaded brush and ends in a wet point.
    let sweep = pose.sheet ? 0 : sin(time * 2.4) * (1 - up)
    let rise = V(
      mix(
        -13.4 + 1.1 * sweep * lift, reach(Pose.nib(.brush) - 4 * Double(hold)), up),
      mix(33.47 - 0.30 * abs(sweep), 40 - Self.point, up) - 3.6 * rub, 0)
    let end = mix(rise, V(11.5, 4.4, 11.8), still)
    let sway = motion * sin(phase - 1.1)
    let a =
      hips + mix(V(-6.49 - 0.8 * hold, 1.67 + 0.8 * sway, -1.4 * sway), V(-16, 0.6, 4), still)
    let b =
      end
      + mix(
        V(-9.62 - 1.2 * hold - 1.0 * sway, -7.28 + 0.8 * breath, 1.6 * sway), V(-20, 0.8, 5), still)
    let nap = mix(1, 0.74, still)
    tail(
      hips + V(-1.6, -0.6, 0), a, b, end,
      [1.65, 4.1 * nap, 4.4 * nap, 6.01 * nap, 5.9 * nap, 4.38 * nap, 2.508, Self.point])

    for side: Float in [-1, 1] {
      // Each ear listens on its own.
      let swivel = 0.35 * pulse(every: 5.1, at: side > 0 ? 1.4 : 3.6, for: 0.7) * lift
      let back = 1.68 * rub + 0.45 * still + 0.25 * hold + 0.08 * motion * sin(2 * phase - 1.4)
      let root = V(-27, 24, side * 51)
      let axis = simd_normalize(
        V(-0.031 - 0.42 * back, 1, side * (0.241 + 0.22 * back + 0.08 * perk + 0.08 * swivel)))
      ear(
        root, axis, length: 65.2, open: V(0.84 - swivel, 0, side * (0.54 + swivel)),
        bend: V(2, 0, -side * 5), to: frame.local(V(sin(pose.yaw), 0, cos(pose.yaw))) * 0.62)
      let base = head + frame * (root * Self.unit(.brush))
      link(base, 5.6, base + frame * (axis * 65.2 * Self.unit(.brush)), 2.4)
    }

    let hum = max(0, sin(time * 5)) * hold
    face = Face(
      pose, frame, jaw: lift * (0.42 * hold + 0.12 * hum + 0.14 * perk),
      flex: flex, meet: 0.02, joy: 0.38 * hold + 0.90 * reachUp,
      brows: (0.8 * hold + 0.3 * perk, 0.8 * hold + 0.9 * perk + 0.5 * peek),
      gaze: mix(V(0.95, 0.08, 0.20), V(-0.35, 0.55, 0.75), peek * up), us: Float(pose.glance))
  }

  // MARK: Joints

  /// The head is modelled in units of the turnaround sheet. One of them, in points.
  static func unit(_ artist: Artist) -> Float { artist == .pencil ? 0.139 : 0.135 }
  /// From the middle of the skull to the middle of the nose.
  /// Flexing the snout lifts the nose without tipping the skull.
  static func muzzle(_ artist: Artist, flex: Float) -> V {
    (artist == .pencil ? V(123.69, -14.3 + 45 * flex, 0) : V(87, -15.7 + 35 * flex, 0)) * unit(artist)
  }
  /// How far the top of the nose stands above its middle.
  static func tip(_ artist: Artist, pitch: Float) -> Float {
    let (x, y): (Float, Float) = artist == .pencil ? (10.8, 10.8) : (8.2, 8.8)
    return simd_length(SIMD2(x * sin(pitch), y * cos(pitch))) * unit(artist)
  }
  static let cap: Float = 4.48, point: Float = 0.55
  static let pad: Float = 2.3

  private mutating func link(_ a: V, _ r: Float, _ b: V, _ s: Float) {
    bones.append(Bone(start: F4(a, r), end: F4(b, s)))
  }

  private func aim(_ pitch: Float, _ look: Float) -> V {
    V(cos(look) * cos(pitch), sin(pitch), sin(look) * cos(pitch))
  }

  /// Diagonal pairs. The planted paw travels backwards with respect to the
  /// shoulder at ground speed. The airborne paw returns in an arc.
  private func stride(_ side: Float, _ pair: Int) -> (Float, Float) {
    // Reverse just the horizontal reach as she backs up. Reversing the
    // phase itself would snap a raised paw to the ground mid-step.
    let back: Float = pose.artist == .brush ? rub : 0
    let k = phase / (2 * .pi) + (side > 0 ? 0 : 0.5) + (pair == 0 ? 0.48 : 0)
    let u = k - floor(k)
    // On two feet she needs a brief overlap to transfer her weight.
    let support = mix(0.39, 0.55, back)
    let cycle = Float(Pose.cycle(pose.artist))
    let v = max(0, (u - support) / (1 - support))
    let run = u < support ? 1 - 2 * u / support : -cos(v * .pi)
    return (cycle * 0.195 * run * (1 - 2 * back) / cos(pose.quarter), sin(v * .pi))
  }

  private func wave(_ foot: inout V, _ reach: V) {
    let lift = Float(pose.paw)
    foot += reach * lift + V(0, 1.0 * lift * sin(time * 13), 0)
  }

  /// Paws climb over a magnified Dock icon.
  private func plant(_ foot: inout V) {
    let x = pose.center + pose.size * Double(pose.across(F4(foot, 0)))
    let rise = (pose.ridge.rise(at: x) - pose.ridge.rise(at: pose.center)) / pose.size
    foot.y += Float(min(6.5, max(-6.5, rise)))
  }

  private mutating func leg(
    _ a: V, _ ra: Float, _ knee: V, _ rk: Float, _ foot: V, _ rf: Float, curl: Float
  ) {
    let ankle = foot + V(-0.12, 1.8, 0)
    link(a, ra, knee, rk)
    link(knee, rk, ankle, rf)
    link(foot, Self.pad, foot + V(2.1, -0.05 + curl, 0), Self.pad - 0.35)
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

  /// Ears turn a little towards whoever is watching.
  private mutating func ear(_ root: V, _ axis: V, length: Float, open: V, bend: V, to viewer: V = V())
  {
    let open = simd_normalize(open) + viewer
    let front = simd_normalize(open - axis * simd_dot(open, axis))
    let ear = Face.Ear(
      root: F4(root, length), axis: F4(axis, 0), front: F4(front, 0), bend: F4(bend, 0))
    if root.z < 0 { ears.0 = ear } else { ears.1 = ear }
  }
  private var ears = (Face.Ear(), Face.Ear())

  /// A soft bump that comes round on its own clock.
  private func pulse(every period: Double, at start: Double, for length: Double) -> Float {
    if pose.sheet { return 0 }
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
  var level = F4()  // up, square to the camera
  var ears = (Ear(), Ear())

  init() {}
  init(
    _ pose: Pose, _ frame: Skull, jaw: Float, flex: Float, meet: Float,
    joy: Float, brows: (Float, Float), gaze: V, us: Float
  ) {
    forward = F4(frame.forward, 0)
    up = F4(frame.up, 0)
    side = F4(frame.side, 0)
    mood = F4(jaw, Float(pose.still), joy, Float(pose.erase))
    // One is wide open. Lids meet low in sleep and high in a smile, and a
    // long note shuts his tight.
    let blink = pose.sheet ? 1 : pose.blink * (1 - Float(ease(Double(joy) * 1.6 - 0.35)))
    let rest = mix(meet, 0.05, joy)
    lids = F4(mix(rest - 0.02, 1.25, blink), mix(rest + 0.02, -1.25, blink), brows.0, brows.1)
    // Look at the word, or straight at you, from whichever way we face. Even at
    // work half of the look is yours, which keeps both eyes soft and open.
    let turn = pose.yaw
    var ahead = gaze
    ahead.z *= pose.sheet ? 0 : cos(turn)
    let viewer = V(sin(turn), 0.08, cos(turn))
    let target = frame.local(
      simd_normalize(
        mix(
          simd_normalize(ahead), viewer,
          pose.sheet ? 0 : max(us, 0.5, 0.8 * sin(Float(pose.turn) * .pi)))))
    self.gaze = F4(simd_normalize(target), flex)
  }
}
private func mix(_ a: V, _ b: V, _ t: Float) -> V { a + (b - a) * t }
