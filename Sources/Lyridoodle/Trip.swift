import Foundation

/// The way back to the left, for the one who has just finished a row.
///
/// With enough time it is a walk at an easy pace, rubbing out the row on the
/// way. When the next turn comes too soon for that, it is a hop off the Dock
/// here and a hop back on over there. Nobody ever has to rush.
struct Trip {
  enum Way { case walk, hop }
  static let easy = 165.0, brisk = 250.0
  static let turning = 0.28, settling = 0.30

  let artist: Artist
  let way: Way
  /// The pen lifts off here.
  let leave: Double
  /// The middle of the animal comes to rest here.
  let spot: Double
  let arrive: Double
  /// Off the end of the Dock. Nobody comes back.
  let exits: Bool
  private let from, seconds, pace, room: Double
  /// Smaller and paler on the seat behind the mark.
  private let sits: Bool

  /// - Parameters:
  ///   - from: The end of the finished row.
  ///   - next: When this animal draws again.
  init(
    _ artist: Artist, from: Double, leave: Double, spot: Double, mark: Double,
    next: Double = .infinity, ready: Double = 0.9, room: Double, exits: Bool = false
  ) {
    self.artist = artist
    self.from = from
    self.leave = leave
    self.room = room
    self.exits = exits
    let distance = abs(from - Pose.rubber(artist) - spot)
    let time = next - leave - ready - Self.turning - Self.settling
    if distance <= Self.brisk * time {
      way = .walk
      self.spot = spot
      seconds = distance / min(Self.brisk, max(Self.easy, distance / (time * 0.85)))
      pace = 1
      arrive = leave + Self.turning + seconds + Self.settling
      sits = !exits && spot != mark
    } else {
      way = .hop
      pace = min(1, max(0.35, (next - leave - 0.12) / 1.5))
      seconds = 0.5 * pace
      let landing = leave + 1.38 * pace
      // Land on the starting mark if the next turn is about to begin.
      let aside = next - landing >= 1.1 && spot != mark
      self.spot = aside ? spot : mark
      sits = aside
      arrive = landing
    }
  }

  private var start: Double { from - Pose.rubber(artist) }
  private func along(_ t: Double) -> Double {
    let u = unit((t - leave - Self.turning) / max(0.001, seconds))
    return exits ? u : u * 0.7 + ease(u) * 0.3
  }
  private func center(_ t: Double) -> Double {
    // She trails her brush. It ends up behind her when she turns around.
    let swing =
      (Pose.rubber(artist) - Pose.nib(artist)) * (1 - ease((t - leave) / Self.turning))
    return mix(start, spot, along(t)) + swing
  }

  /// What is left of the finished row ends here.
  func edge(_ t: Double, right: Double) -> Double {
    switch way {
    case .walk:
      return t < leave + Self.turning ? right + 8 : min(right + 8, center(t) + Pose.rubber(artist))
    case .hop:
      return mix(right + 8, 0, pow(unit((t - leave) / (0.42 * pace)), 1.6))
    }
  }
  /// When the last of a row that begins here is gone.
  func clears(_ x: Double) -> Double {
    if way == .hop { return leave + 0.42 * pace }
    var a = leave + Self.turning
    var b = a + seconds
    guard edge(b, right: from) <= x + 1 else { return b }
    for _ in 0..<24 {
      let m = (a + b) / 2
      if edge(m, right: from) > x + 1 { a = m } else { b = m }
    }
    return b
  }

  /// - Parameters:
  ///   - tool: How far the tool was up when the pen was lifted.
  ///   - pressing: Something is left to rub out.
  func pose(_ t: Double, tool: Double, moving: Double, pressing: Double) -> Pose {
    let dog = artist == .pencil
    let age = t - leave
    if way == .hop { return leap(t, tool: tool) }
    let u = unit((age - Self.turning) / max(0.001, seconds))
    let x = center(t)
    let done = leave + Self.turning + seconds
    let turned =
      ease(age / 0.32) * (exits ? 1 : 1 - ease((t - done + 0.04) / Self.settling))
    let reach = ease((age - 0.06) / 0.24)
    let walking =
      ease((age - 0.2) / 0.16) * (exits ? 1 : 1 - ease((t - done + 0.05) / 0.16))
    let begun = from - Pose.nib(artist)
    var pose = Pose(
      artist: artist, center: x, clock: t, travel: from + begun - x,
      writing: tool * (1 - ease(age / 0.26)), turn: turned,
      stride: max(moving * (1 - ease(age / 0.18)), walking))
    pose.erase = reach * pressing
    // Her brush is her duster, so it stays up for as long as there is work.
    if !dog { pose.writing = max(pose.writing, pose.erase) }
    let rest = sits ? ease((u - 0.7) / 0.3) : 0
    pose.size = 1 - 0.12 * rest
    pose.opacity = 1 - 0.2 * rest
    if exits { pose.opacity = 1 - ease((u - 0.86) / 0.14) }
    // A satisfied blink as he swings the eraser round.
    if dog && age < 0.36 {
      pose.squint = ease((turned - 0.07) / 0.16) * (1 - ease((turned - 0.47) / 0.18))
    }
    return pose
  }

  private func leap(_ t: Double, tool: Double) -> Pose {
    // A throw: up a little, then down behind the edge of the Dock.
    func height(_ u: Double) -> Double { 97 * u - 149 * u * u }
    let off = from - Pose.nib(artist)
    let out = unit((t - leave - 0.06 * pace) / seconds)
    let back = unit((t - arrive + seconds) / seconds)
    var pose = Pose(artist: artist, center: off, clock: t, travel: 0, writing: 0)
    if back <= 0 {
      pose.center = off + min(40, max(0, room - 34 - off)) * out
      pose.air = height(out)
      pose.returnFade = 1 - ease(out / 0.7)
      pose.writing = tool * (1 - ease((t - leave) / (0.2 * pace)))
      pose.opacity = 1 - ease((out - 0.86) / 0.12)
      pose.travel = from + 9 * out
      pose.stride = ease(out / 0.2)
    } else {
      pose.center = spot - 34 * (1 - back)
      pose.air = height(1 - back)
      pose.returnFade = ease((back - 0.3) / 0.7)
      pose.size = sits ? 0.88 : 1
      pose.opacity = (sits ? 0.8 : 1) * ease(back / 0.14)
      pose.travel = spot - 9 * (1 - back)
      pose.stride = 1 - ease((back - 0.8) / 0.2)
    }
    return pose
  }
}
