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
    if abs(drift) > 0.024 { origin -= min(0.014, max(-0.014, drift * 0.25)) }
    return false
  }
}

extension Sheet {
  /// A better match often arrives while the first line is being sung.
  /// Wait for the next vocal entrance so a word never changes under the nose.
  func pickup(after position: Double, replacing original: Sheet) -> Double {
    guard let active = original.rows.last(where: { $0.start <= position }),
      position < active.end
    else { return position }
    let next = original.rows.first { $0.start > position }?.start ?? active.end
    let boundary = min(active.end, next)
    let candidate = rows.first { $0.start > position && $0.start >= boundary - 0.22 }
    return candidate?.start ?? .infinity
  }
}
