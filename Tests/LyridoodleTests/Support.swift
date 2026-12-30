import Foundation

@testable import Lyridoodle

/// Whole songs without a note, one for each way a song can go.
enum Shape: String, CaseIterable {
  case normal, instant, longIntro, slow, fast, breaks, single, longLines, duet

  var sheet: Sheet {
    var rows = [LyricRow]()
    var t = 5.0
    let words = [
      "A copper penny for the moon", "and a cup of sky", "Slip", "Our kitchen stars are turning blue",
      "云朵挂在我的鞋带上", "Every pocket holds a little lantern for the train",
    ]
    func sing(_ text: String, _ seconds: Double, exact: Bool = false, pause: Double = 0.02) {
      rows.append(LyricRow(tokens: Timings.estimate(text, from: t, to: t + seconds), exact: exact))
      t += seconds + pause
    }
    switch self {
    case .normal:
      for i in 0..<30 { sing(words[i % 6], [3.1, 2.2, 0.8, 3.4, 2.6, 4][i % 6], exact: i % 3 == 0) }
    case .instant:
      t = 0.2
      for i in 0..<12 { sing(words[i % 6], 2.4) }
    case .longIntro:
      t = 58
      for i in 0..<12 { sing(words[i % 6], 2.8, pause: 0.4) }
    case .slow:
      for i in 0..<14 { sing(words[i % 6], 9, exact: true, pause: [1.2, 6, 0.3, 8.8][i % 4]) }
    case .fast:
      t = 2
      for i in 0..<90 { sing(words[i % 6], [0.9, 0.6, 0.3, 1.1, 0.8, 1.2][i % 6], exact: i % 2 == 0) }
    case .breaks:
      for i in 0..<18 { sing(words[i % 6], 3, pause: [0.1, 0.1, 24, 0.1, 9.05, 0.1, 95][i % 7]) }
    case .single: sing("Only this", 4)
    case .longLines:
      for _ in 0..<5 {
        sing("A copper penny, a cup of sky, a tiny clock to count the snow, " + words[5], 7)
      }
    case .duet:
      // Two voices. The second one comes in before the first is done.
      for i in 0..<16 { sing(words[i % 6], 3, exact: true, pause: i.isMultiple(of: 2) ? -0.8 : 0.3) }
    }
    return Sheet(rows: rows, source: "Test")
  }
}

/// Everything that must be true at every moment of any song.
func faults(in sheet: Sheet, width: Double, style: Style = Style(), title: String? = nil) -> [String] {
  var found = [String]()
  func fault(_ what: String, _ t: Double) {
    if found.count < 12 { found.append("\(what) at \(String(format: "%.2f", t)) s, \(Int(width)) pt") }
  }
  var opening: Opening?
  if let title {
    let line = Score(
      width: width,
      sheet: Sheet(
        rows: [LyricRow(tokens: Timings.estimate(title, from: 0.7, to: 2.4), exact: false)],
        source: "Title"), style: style
    ).lines[0]
    if case .stage(let act) = Opening.plan(
      title: line, began: 0, voice: .at(sheet.rows[0].start, known: 0.4), room: width)
    {
      opening = act
      if act.ready > sheet.rows[0].start + 0.001 { fault("the opening is late", act.ready) }
    }
  }
  let score = Score(width: width, sheet: sheet, style: style)
  let plan = Plan(score, width: width, opening: opening)
  let squeeze = { (s: String) in s.filter { !$0.isWhitespace } }
  if squeeze(score.lines.map(\.text).joined()) != squeeze(sheet.rows.map(\.text).joined()) {
    fault("words are missing", 0)
  }
  for (i, line) in score.lines.enumerated() {
    if line.right > width - Score.margin + 0.01 || line.x < Score.inset - 0.01 {
      fault("a line leaves the Dock", line.start)
    }
    for t in [line.start + 0.03, (line.start + line.end) / 2, line.end - 0.12]
    where score.index(at: t) == i && t > line.start && t < line.end {
      // A duet may start the next line early. Only the one that leads counts.
      if plan.alpha(i, t) < 0.9 { fault("a sung line is hidden", t) }
      if t > line.start + 0.2, plan.raised(i, t) > 0 { fault("a sung line is above", t) }
    }
    // There is time to read it before it is sung, unless the song is a blur.
    if i > 0, line.start - score.lines[i - 1].start > 1.2, plan.alpha(i, line.start - 0.6) < 0.6 {
      fault("a line comes late", line.start)
    }
  }

  let step = 1.0 / 60
  var last = [Artist: Pose]()
  let end = score.lines.last!.end + 14
  var t = opening == nil ? max(0, score.lines[0].start - 8) : 0
  while t < end {
    let index = score.index(at: t)
    let line = score.lines[index]
    let singing = t >= line.start && t < line.end
    let singer = score.artist(line.pass)
    for who in [Artist.pencil, .brush] {
      let pose = plan.pose(who, t)
      if ![pose.center, pose.travel, pose.air, pose.size].allSatisfy(\.isFinite) {
        fault("a broken pose", t)
      }
      if singing && who == singer {
        let tip = pose.center + Pose.nib(who) - (who == .pencil ? -5 : 4) * pose.stretch
        if pose.writing < 0.999 || abs(tip - score.cue(at: t).tip) > 0.01 {
          fault("the tool is off the word", t)
        }
      } else if let old = last[who], min(old.opacity, pose.opacity) > 0.05 {
        // Nobody jumps from one place to another, or runs like mad.
        let limit = pose.air != 0 || old.air != 0 ? 14.0 : 9.0
        let crossing = who == singer && t < line.end + line.gap
        if abs(pose.center - old.center) > limit && !crossing {
          fault("\(who) leaps \(Int(pose.center - old.center)) pt", t)
        }
        if abs(pose.air - old.air) > 24 { fault("\(who) drops", t) }
      }
      last[who] = pose
      // The rubber only works where there is something to rub out.
      if pose.erase > 0.5, opening == nil || t > opening!.ready,
        let turn = plan.turns.last(where: { score.artist(score.lines[$0.last].pass) == who && $0.start <= t })
      {
        let old = score.lines[turn.last]
        if plan.alpha(turn.last, t) < 0.1 || plan.edge(turn.last, t) < old.x + 0.8 {
          fault("\(who) rubs out nothing", t)
        }
      }
    }
    // Two lines never lie on top of each other.
    var ink = [(Double, Double)]()
    for i in max(0, index - 9)...min(score.lines.count - 1, index + 3) {
      let alpha = plan.alpha(i, t)
      let right = min(score.lines[i].right, plan.edge(i, t))
      if alpha > 0.55, right > score.lines[i].x + 1, plan.raised(i, t) < 0.6 {
        ink.append((score.lines[i].x, right))
      }
    }
    ink.sort { $0.0 < $1.0 }
    for (a, b) in zip(ink, ink.dropFirst()) where a.1 > b.0 + 2 { fault("lines overlap", t) }
    t += step
  }
  return found
}
