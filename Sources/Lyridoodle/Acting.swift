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
        squint = swell((t - 1.83) / 0.5)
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

  /// Nobody sings for a while. Sniff the air, look at whoever is watching,
  /// and doze off. Wake up in good time.
  mutating func settle(age: Double, left: Double) {
    let dog = artist == .pencil
    let late = dog ? 0.0 : 0.7
    let sniff = swell((age - 0.3 - late) / 1.5)
    let wake = ease((left - 1.0) / 0.9)
    // Look around once in a while before going to sleep.
    let again = swell((age - 3.0 - late) / 1.6)
    attention = max(sniff, 0.8 * again) * wake
    glance = max(sniff, again) * wake
    paw = swell((age - 1.7 - late) / 1.2) * (dog ? 1 : 0.5) * wake
    still = ease((age - 5.2 - late) / 1.5) * wake * (left > 1 ? 1 : 0)
  }

  /// The one who isn't drawing steals a look now and then, and rests its eyes.
  mutating func idle(age: Double, left: Double) {
    guard age.isFinite else { return }
    let beat = age.truncatingRemainder(dividingBy: 12)
    let wake = ease((left - 0.6) / 0.78)
    let stretch = wake * swell((beat - 4.8) / 1.8)
    let drowse = wake * ease((beat - 7.6) / 1.6) * (1 - ease((beat - 10.7) / 1.15))
    glance = stretch
    attention = stretch * 0.45
    paw = stretch * 0.34
    still = drowse * 0.8
    squint = drowse
  }
}
