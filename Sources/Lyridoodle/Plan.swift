import Foundation

/// The whole performance, worked out before the first note.
///
/// Every line knows when it appears and when it is gone, and both animals know
/// where they are at any moment. Everything is a function of the time in the
/// song, so pausing and seeking need no memory of what was on screen before.
struct Plan {
  /// One row, and the way back from it.
  struct Turn {
    let start, end: Double
    /// When the other one takes over, and when it is this one's turn again.
    let handover, next: Double
    let last: Int
    let trip: Trip
  }
  struct Showing {
    var appear = -Double.infinity
    var rise = 0.35
    var fade: (at: Double, length: Double)?
    /// The end of a row is rubbed out on the way back.
    var turn: Int?
    var gone = Double.infinity
    /// It waited above the line before it, and comes down here.
    var drop: (at: Double, length: Double)?

    /// One while it waits above, zero in its place.
    func raised(_ t: Double) -> Double {
      drop.map { 1 - ease((t - $0.at) / $0.length) } ?? 0
    }
    func alpha(_ t: Double) -> Double {
      guard t >= appear, t < gone else { return 0 }
      let out = fade.map { 1 - ease((t - $0.at) / max(0.001, $0.length)) } ?? 1
      return min(ease((t - appear) / max(0.001, rise)), out)
    }
  }

  let score: Score
  let turns: [Turn]
  let lines: [Showing]
  let opening: Opening?
  private let entrance: (at: Double, seconds: Double)?
  private let arrival: Double?

  static func mark(_ who: Artist, _ score: Score) -> Double { score.home - Pose.nib(who) }
  /// Where to wait, just behind the mark of the other one.
  static func seat(_ who: Artist, _ score: Score) -> Double {
    score.home - Score.inset + (who == .pencil ? 52 : 26)
  }

  /// - Parameters:
  ///   - arrival: The song has just started, without time for a title.
  ///   - covered: Something else is above the first line until then.
  init(
    _ score: Score, width: Double, opening: Opening? = nil, arrival: Double? = nil,
    covered: Double = -.infinity
  ) {
    self.score = score
    self.opening = opening
    self.arrival = arrival
    let rows = score.lines
    let count = score.passes.count
    var turns = [Turn]()
    for (p, range) in score.passes.enumerated() {
      let who = score.artist(p)
      let last = rows[range.upperBound - 1]
      let start = rows[range.lowerBound].start
      func starts(_ q: Int) -> Double {
        q < count ? rows[score.passes[q].lowerBound].start : .infinity
      }
      let handover = starts(p + 1)
      let next = starts(p + 2)
      let gap = handover - last.end
      // Stay on the last word for a moment if the song does.
      let leave = last.end + max(0, min(gap, 0.9 + 0.8 * ease((gap - 1) / 6)))
      let mark = Self.mark(who, score)
      // After the very last row, sit down next to the other one.
      let seat =
        p < count - 1 || count == 1
        ? Self.seat(who, score) : Self.seat(who.partner, score) + (who == .pencil ? 62 : 64)
      turns.append(
        Turn(
          start: start, end: last.end, handover: handover, next: next, last: range.upperBound - 1,
          trip: Trip(
            who, from: last.departure, leave: leave, spot: seat, mark: mark, next: next,
            room: width)))
    }
    self.turns = turns

    let begin = rows.first?.start ?? 0
    var shows = [Showing](repeating: Showing(), count: rows.count)
    for (i, row) in rows.enumerated() {
      // When it goes.
      let turn = turns[row.pass]
      if i != turn.last {
        let after = rows[i + 1]
        let length = min(0.6, max(0.12, (after.end - after.start) * 0.5))
        shows[i].fade = (after.start, length)
        shows[i].gone = after.start + length
      } else {
        shows[i].turn = row.pass
        shows[i].gone = turn.trip.clears(row.x)
        let gap = turn.handover - row.end
        if i + 1 < rows.count {
          let after = rows[i + 1]
          if after.right + 10 > row.x, gap < Score.interval {
            // The two can't be shown at once. Change over in the pause, or
            // at the very moment the next one is sung.
            let length = gap > 0.5 ? min(0.4, gap * 0.25) : min(0.1, (after.start - row.start) * 0.32)
            // Use the breath for a single-row handover whenever there is
            // room for the fade and at least 0.9 seconds of reading time.
            let hold = gap >= 1.3 ? min(1.65, gap * 0.36, gap - length - 0.9) : gap * 0.36
            let at = gap > 0.5 ? row.end + hold : after.start - length
            shows[i].fade = (at, length)
          } else {
            // Something further on may need the room before it is rubbed out.
            let end = turns.indices.contains(row.pass + 1) ? turns[row.pass + 1].last : i
            if i + 2 <= end, let j = (i + 2...end).first(where: { rows[$0].right + 10 > row.x }) {
              let limit = max(rows[j - 1].start, rows[j].start - 1.2)
              if limit < shows[i].gone {
                let length = min(0.4, max(0.1, (limit - row.end) * 0.6))
                shows[i].fade = (max(row.end, limit - length), length)
              }
            }
          }
          if let fade = shows[i].fade { shows[i].gone = min(shows[i].gone, fade.at + fade.length) }
        }
      }
      // When it comes.
      var at: Double
      if i == 0 {
        at = max(opening?.clear ?? -.infinity, begin - 2.4)
      } else {
        at = rows[i - 1].start + 0.05
        let gap = row.start - rows[i - 1].end
        if gap > 6 {
          // Ease into an instrumental break without switching abruptly at nine seconds.
          let breath = ease((gap - 6) / (Score.interval - 6))
          at = max(at, rows[i - 1].end + (gap - 2.4) * breath)
        }
        for k in max(0, i - 8)..<i where rows[k].x < row.right + 10 && rows[k].right + 10 > row.x {
          at = max(at, shows[k].gone - 0.06)
        }
      }
      // Too late to read ahead. Let it wait above the line in its way.
      let early = i == 0 ? .infinity : max(rows[i - 1].start + 0.12, covered)
      if !score.centered, row.start - at < 0.9, row.start - early > 0.4 {
        for k in max(0, i - 8)..<i {
          guard let fade = shows[k].fade, shows[k].gone > row.start - 0.05 else { continue }
          shows[k].fade = (row.start - 0.04, 0.12)
          shows[k].gone = max(fade.at, row.start - 0.04) + 0.12
        }
        shows[i].drop = (min(at, row.start - 0.05), 0.18)
        at = early
      }
      at = min(at, row.start - 0.06)
      shows[i].appear = at
      shows[i].rise = min(0.35, max(0.05, (row.start - at) * 0.8))
    }
    lines = shows

    if let opening {
      let ready = opening.ready
      let first = turns.first.map { min($0.end, $0.handover) } ?? .infinity
      let early = begin - ready > 5
      let at = early ? ready + 0.9 : begin + min(0.55, max(0, (first - begin) * 0.2))
      entrance = (at, early ? 1.1 : min(0.95, max(0.3, (first - begin) * 0.4)))
    } else {
      entrance = arrival.map { ($0 + 0.4, 0.9) }
    }
  }

  // MARK: Silence

  /// Three dots keep the place of the next line during a long break.
  struct Rest {
    let since, until, x: Double
  }
  func rest(_ t: Double) -> Rest? {
    let i = score.index(at: t)
    let next: Int, since: Double
    if let first = score.lines.first, t < first.start {
      guard let opening else { return nil }
      (next, since) = (0, opening.clear + 0.6)
    } else {
      guard i + 1 < score.lines.count, score.lines[i + 1].start - score.lines[i].end >= Score.interval
      else { return nil }
      let gone = lines[i].gone
      (next, since) = (i + 1, (gone.isFinite ? gone : score.lines[i].end + 2) + 0.6)
    }
    let until = lines[next].appear
    guard until - since > 1.5, t >= since, t < until else { return nil }
    return Rest(since: since, until: until, x: score.lines[next].x)
  }

  /// The part without singing around this moment, if it is long enough to sit down.
  func hush(_ t: Double) -> (since: Double, until: Double)? {
    guard let first = score.lines.first else { return nil }
    if t < first.start {
      let since = opening?.ready ?? (first.start - 60)
      return first.start - since > 3 && t >= since ? (since, first.start) : nil
    }
    let i = score.index(at: t)
    let line = score.lines[i]
    if t <= line.end { return nil }
    let until = i + 1 < score.lines.count ? score.lines[i + 1].start : .infinity
    return until - line.end >= Score.interval ? (line.end, until) : nil
  }

  // MARK: The lines

  func alpha(_ i: Int, _ t: Double) -> Double { lines[i].alpha(t) }
  func raised(_ i: Int, _ t: Double) -> Double { lines[i].raised(t) }
  func edge(_ i: Int, _ t: Double) -> Double {
    guard let turn = lines[i].turn, t >= turns[turn].trip.leave else { return .infinity }
    return turns[turn].trip.edge(t, right: score.lines[i].right)
  }

  // MARK: The animals

  func pose(_ who: Artist, _ t: Double) -> Pose {
    // Turns alternate. Only the current and preceding passes can own this pose.
    let current = score.lines[score.index(at: t)].pass
    let p = score.artist(current) == who ? current : current - 1
    guard p >= 0, turns[p].start <= t else { return before(who, t) }
    let turn = turns[p]
    if t < turn.trip.leave { return write(who, t, turn) }
    if t < turn.trip.arrive {
      let still = turn.trip.leave - turn.end > 0.15
      let i = turn.last
      let line = score.lines[i]
      let ink = alpha(i, t)
      let press = ease((edge(i, t) - line.x - 0.8) / 14) * ease((ink - 0.1) / 0.5)
      var pose = turn.trip.pose(
        t, tool: write(who, turn.trip.leave - 0.0001, turn).writing, moving: still ? 0 : 1,
        pressing: press)
      pass(&pose, t)
      return pose
    }
    return wait(who, t, spot: turn.trip.spot, since: turn.trip.arrive, next: turn.next)
  }

  /// Slip behind the one who is drawing.
  private func pass(_ pose: inout Pose, _ t: Double) {
    let index = score.index(at: t)
    let singer = score.artist(score.lines[index].pass)
    guard singer != pose.artist, pose.air == 0 else { return }
    let other = score.cue(at: t).tip - Pose.nib(singer)
    let near = 1 - ease((abs(pose.center - other) - 14) / 40)
    pose.opacity *= 1 - 0.3 * near
    pose.size *= 1 - 0.1 * near
  }

  private func write(_ who: Artist, _ t: Double, _ turn: Turn) -> Pose {
    let cue = score.cue(at: t)
    let line = score.lines[cue.index]
    var pose = Pose.writer(cue, clock: t)
    let breath = line.breath(at: t)
    pose.stride *= 1 - breath
    pose.glance = breath * 0.6
    pose.attention = breath * 0.65
    guard t > line.end else { return pose }
    // Between two lines. Lower the pen in a longer pause, and look up.
    let age = t - line.end
    let ends = cue.index == turn.last
    let until = ends ? turn.trip.leave : line.end + line.gap - 0.45
    if until - line.end > 0.12 {
      pose.stride = (1 - ease(age / 0.18)) + (ends ? 0 : ease((t - until) / 0.15))
    }
    let pause = until - line.end
    if pause > 0.7 {
      let down = ease((age - 0.12) / 0.4) * (ends ? 1 : ease((until + 0.12 - t) / 0.4))
      pose.writing = 1 - down
      let look = swell((age - 0.4) / min(2.4, pause))
      pose.attention = max(pose.attention, 0.8 * look * down)
      pose.glance = max(pose.glance, look * down)
    }
    if cue.index == score.lines.count - 1 {
      // The end of the song. He is rather pleased.
      let bow = swell((age - 0.05) / 1.5)
      pose.attention = bow
      pose.glance = bow
      pose.squint = swell((age - 0.7) / 0.4)
    }
    return pose
  }

  private func before(_ who: Artist, _ t: Double) -> Pose {
    let leads = who == score.first
    let next = turns.indices.first { score.artist($0) == who }.map { turns[$0].start } ?? .infinity
    if leads {
      if let opening, t < opening.ready { return opening.dog(t) }
      let mark = Self.mark(who, score)
      if let arrival, t < arrival + 0.7 {
        var pose = Opening.enter(t, from: arrival, to: mark)
        // The first word may not wait for him.
        if next < arrival + 0.7 {
          pose = Opening.enter(mix(arrival, arrival + 0.83, unit((t - arrival) / max(0.1, next - arrival))),
            from: arrival, to: mark)
          pose.clock = t
        }
        return pose
      }
      return wait(who, t, spot: mark, since: opening?.ready ?? arrival ?? -.infinity, next: next)
    }
    let seat = Self.seat(who, score)
    if let entrance {
      let u = unit((t - entrance.at) / entrance.seconds)
      if u < 1 {
        let x = mix(-36, seat, ease(u))
        return Pose(
          artist: who, center: x, clock: t, travel: x, writing: 0, stride: swell(ease(u)),
          size: 0.88, opacity: 0.8 * ease(u / 0.25))
      }
    }
    return wait(
      who, t, spot: seat, since: entrance.map { $0.at + $0.seconds } ?? -.infinity, next: next)
  }

  /// Out of the way, until it is time to step up to the mark.
  private func wait(_ who: Artist, _ t: Double, spot: Double, since: Double, next: Double) -> Pose {
    let mark = Self.mark(who, score)
    var step = next - 1.0
    // In a pause, step up before the other one comes back to sit down.
    if let turn = turns.first(where: { $0.handover == next && next - $0.end > 1.8 }) {
      step = min(step, turn.trip.leave + 0.1)
    }
    step = max(step, since)
    let u = ease((t - step) / min(0.8, max(0.1, next - step - 0.1)))
    let x = mix(spot, mark, spot == mark ? 1 : u)
    var pose = Pose(
      artist: who, center: x, clock: t, travel: score.home + x - mark,
      writing: ease((t - next + 0.62) / 0.42), stride: spot == mark ? 0 : swell(u),
      size: mix(0.88, 1, spot == mark ? 1 : u), opacity: mix(0.8, 1, spot == mark ? 1 : u))
    // Lift the first paw just before the first word.
    pose.stride = max(pose.stride, ease(1 - (next - t) / 0.14))
    if pose.stride > 0 || pose.writing > 0 { return pose }
    if let hush = hush(t) {
      let settled = t > step + 0.9
      pose.settle(age: t - (settled ? step + 0.9 : max(since, hush.since)),
        left: (settled ? min(hush.until, next - 0.62) : min(hush.until, step)) - t)
    } else {
      pose.idle(age: t - since, left: step - t)
    }
    return pose
  }
}
