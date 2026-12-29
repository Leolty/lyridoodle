import Foundation

/// The score freezes at the last sample. Small reactions use a separate
/// clock, so the writing point stays on its syllable for the whole pause.
enum Interlude {
  case playing
  case paused(Double)
  case stopped(Double)
  static let settleTime = 3.8
  static let exitTime = 8.1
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
      let wake = (dog ? 3.22 : 2.38)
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
      opacity *= 1 - ease((t - 7.55) / 0.54)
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
