import Foundation

/// Reconcile Music's occasional position samples with a continuous animation clock.
/// Reject the few milliseconds of variation between Apple events. A seek is immediate.
struct Playback {
  private var origin = 0.0
  mutating func reset(at now: Double, position: Double = 0) { origin = now - position }
  func position(at now: Double) -> Double { max(0, now - origin) }
  @discardableResult
  mutating func sample(_ position: Double, at now: Double, reset: Bool) -> Bool {
    let drift = position - self.position(at: now)
    if reset || abs(drift) > 0.22 {
      self.reset(at: now, position: position)
      return true
    }
    if abs(drift) > 0.024 { origin -= min(0.032, max(-0.032, drift * 0.45)) }
    return false
  }
}

extension Sheet {
  /// Better timing often arrives while somebody is singing already. Take over
  /// where a new row starts, so no word changes under the nose.
  func takeover(from plan: Plan, after t: Double) -> (at: Double, row: Double, artist: Artist)? {
    for (p, turn) in plan.turns.enumerated() where turn.start > t + 0.15 {
      if let row = rows.first(where: { abs($0.start - turn.start) < 0.7 }) {
        return (min(row.start, turn.start) - 0.02, row.start, plan.score.artist(p))
      }
    }
    return nil
  }
}
