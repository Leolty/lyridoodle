import Foundation
import Testing

@testable import Lyridoodle

@Test(arguments: Shape.allCases, [420.0, 830, 1670])
func everySong(_ shape: Shape, _ width: Double) {
  #expect(faults(in: shape.sheet, width: width) == [])
  #expect(faults(in: shape.sheet, width: width, title: "Paper Moons") == [])
}

@Test(arguments: Style.sizes) func everySize(_ size: Double) {
  for face in Typeface.all {
    #expect(faults(in: Shape.longLines.sheet, width: 700, style: Style(family: face.name, size: size)) == [])
  }
}

// MARK: The opening

private func opening(_ title: String, first: Double?, known: Double = 0.4, width: Double = 1200)
  -> Opening.Billing
{
  let sheet = Sheet(
    rows: [
      LyricRow(
        tokens: Timings.estimate(title, from: 0.7, to: 0.7 + Opening.writing(title)), exact: false)
    ], source: "Title")
  return Opening.plan(
    title: Score(width: width, sheet: sheet).lines[0], began: 0,
    voice: first.map { .at($0, known: known) } ?? .none(known: known), room: width)
}

@Test func openingFitsTheIntro() throws {
  // Singing right away: a small credit. There is no time for a show.
  for first in [0.0, 0.8, 1.6] {
    guard case .corner = opening("Paper Moons", first: first) else {
      Issue.record("No room for a title before \(first)")
      continue
    }
  }
  // A few seconds: a title, and a hop back to the mark.
  guard case .stage(let short) = opening("Paper Moons", first: 3.2) else {
    Issue.record("Expected a title")
    return
  }
  #expect(short.trip.way == .hop && short.ready <= 3.2)
  // Time enough: he rubs it out on the way. A long intro never holds it for long.
  for first in [7.0, 12, 58] {
    guard case .stage(let act) = opening("Paper Moons", first: first) else {
      Issue.record("Expected a title")
      continue
    }
    #expect(act.trip.way == .walk && act.ready <= first)
    let enjoyed = act.trip.leave - act.wrote
    #expect(enjoyed > 0.59 && enjoyed < 4.6)
    #expect(act.titleAlpha(act.wrote) == 1 && act.artistAlpha(act.wrote + 0.3) == 1)
    #expect(act.titleAlpha(act.clear) == 0 && act.artistAlpha(act.trip.leave + 0.2) == 0)
  }
}

@Test func openingWithoutWords() {
  // He signs the title, and leaves the Dock empty.
  guard case .stage(let act) = opening("Paper Moons", first: nil, known: 1.5) else {
    Issue.record("Expected a title")
    return
  }
  #expect(act.trip.exits && act.dog(act.ready + 0.1).opacity < 0.01)
}

@Test @MainActor func longNames() {
  let font = Style().font
  let name = Credit.fit("A Very Long Name for a Song That Never Seems to End", font, 200)
  #expect(name.hasSuffix("…") && name.hasPrefix("A Very"))
  #expect((name as NSString).size(withAttributes: [.font: font]).width <= 200)
  #expect(Credit.fit("Short", font, 200) == "Short")
}

// MARK: Rows

@Test @MainActor func apostrophesAreCurly() {
  let tokens = Timings.estimate("Don't say it's over", from: 1, to: 4)
  let sheet = Sheet(rows: [LyricRow(tokens: tokens, exact: false)], source: "Test")
  #expect(Score(width: 900, sheet: sheet).lines[0].text == "Don’t say it’s over")
  #expect(sheet.rows[0].text == "Don't say it's over")
  #expect(Credit.fit("Destiny's Child", .systemFont(ofSize: 14), 400) == "Destiny’s Child")
}

@Test func creditKeepsItsCorner() {
  let corner = Score.Corner(width: 220, until: 5.5)
  let score = Score(width: 1200, sheet: Shape.instant.sheet, corner: corner)
  #expect(score.creditFits)
  for line in score.lines where line.start < 5.5 { #expect(line.right <= 1200 - Score.margin - 220) }
  // On a short Dock the words come first, and the name goes above them.
  #expect(!Score(width: 420, sheet: Shape.instant.sheet, corner: corner).creditFits)
}

@Test func hopOrWalk() {
  func trip(_ next: Double) -> Trip {
    Trip(.brush, from: 900, leave: 0, spot: 26, mark: 122, next: next, room: 1200)
  }
  #expect(trip(30).way == .walk && trip(.infinity).way == .walk)
  #expect(trip(2).way == .hop && trip(0.8).way == .hop)
  #expect(trip(2).arrive < 2 && trip(0.8).arrive < 0.8)
  // Behind the Dock in between, and down on it again.
  let hop = trip(2.5)
  let away = stride(from: 0.0, to: hop.arrive, by: 0.01).map {
    hop.pose($0, tool: 1, moving: 1, pressing: 0)
  }
  #expect(away.contains { $0.air > 10 } && away.contains { $0.opacity < 0.01 })
  #expect(abs(hop.pose(hop.arrive, tool: 1, moving: 1, pressing: 0).air) < 0.01)
}

@Test func betterTimingTakesOver() throws {
  let lines = Sheet(
    rows: Shape.normal.sheet.rows.map {
      LyricRow(tokens: Timings.estimate($0.text, from: $0.start, to: $0.end), exact: false)
    }, source: "Lines")
  let words = Sheet(
    rows: lines.rows.map { row in
      LyricRow(
        tokens: row.tokens.map { LyricToken(text: $0.text, start: $0.start + 0.05, end: $0.end + 0.05) },
        exact: true)
    }, source: "Words")
  #expect(words.improves(lines) && !lines.improves(words))
  let plan = Plan(Score(width: 900, sheet: lines), width: 900)
  let next = try #require(words.takeover(from: plan, after: 12))
  #expect(next.at > 12)
  let after = Score(width: 900, sheet: words, turn: (next.row, next.artist))
  let line = after.lines[after.index(at: next.row)]
  #expect(line.x == after.home && after.artist(line.pass) == next.artist)
}

@Test func pausesAndBreaths() throws {
  let row = LyricRow(
    tokens: [
      LyricToken(text: "Blink ", start: 0, end: 0.5), LyricToken(text: "twice", start: 4, end: 5),
    ], exact: true)
  let line = try #require(
    Score(width: 680, sheet: Sheet(rows: [row], source: "Test")).lines.first)
  #expect(line.tip(at: 2) == line.words[0].right)
  #expect(line.breath(at: 2) == 1 && line.breath(at: 4) == 0)
  #expect(line.tip(at: 4) == line.words[1].left)
}

@Test func breaksAreQuiet() {
  let score = Score(width: 1200, sheet: Shape.breaks.sheet)
  let plan = Plan(score, width: 1200)
  for (a, b) in zip(score.lines, score.lines.dropFirst()) where b.start - a.end > 40 {
    for who in [Artist.pencil, .brush] {
      let pose = plan.pose(who, (a.end + b.start) / 2)
      #expect(pose.still == 1 && pose.stride == 0 && pose.writing == 0 && pose.erase == 0)
      // Awake again in time.
      #expect(plan.pose(who, b.start - 0.7).still < 0.05)
    }
  }
}

@Test func clockIgnoresJitter() {
  var clock = Playback()
  clock.reset(at: 100)
  #expect(!clock.sample(3.004, at: 103, reset: false) && clock.position(at: 103) == 3)
  #expect(clock.sample(12, at: 104, reset: false) && clock.position(at: 104) == 12)
}

/// The last row belongs to one of them. The other one is out of the way.
@Test func roomForTheLastRow() throws {
  for shape in [Shape.normal, .breaks, .slow] {
    let sheet = Sheet(rows: Array(shape.sheet.rows.prefix(4)), source: "Test")
    let plan = Plan(Score(width: 760, sheet: sheet), width: 760)
    let last = try #require(plan.score.lines.last)
    let singer = plan.score.artist(last.pass)
    let rest = plan.turns[last.pass - 1].trip
    #expect(rest.spot == Plan.seat(singer.partner, plan.score))
    let end = last.end + 12
    #expect(abs(plan.pose(.pencil, end).center - plan.pose(.brush, end).center) > 40)
  }
}

/// A held word rises a little and comes down again. Nothing else moves.
@Test func aHeldWord() throws {
  let rows = Phrase.rows([Phrase("Hold the light above", [0.4, 0.3, 2.6, 0.5])], from: 2)
  let line = Score(width: 900, sheet: Sheet(rows: rows, source: "")).lines[0]
  let held = try #require(line.held.first)
  #expect(line.held.count == 1 && held.left == line.words[2].left)
  #expect(held.rise(at: held.start) == 0 && held.rise(at: held.end + 0.6) == 0)
  #expect(held.rise(at: held.end - 0.4) > 0.9)
  let guessed = Score(
    width: 900, sheet: Sheet(rows: [LyricRow(tokens: rows[0].tokens, exact: false)], source: ""))
  #expect(guessed.lines[0].held.isEmpty, "never without the time of the word")
}

@Test func aLongBreak() throws {
  let rows = Phrase.rows([Phrase("One more", [0.5, 0.8])], from: 1) + Phrase.rows([Phrase("and again", [0.5, 0.8])], from: 24)
  let plan = Plan(Score(width: 900, sheet: Sheet(rows: rows, source: "")), width: 900)
  let rest = try #require(plan.rest(12))
  #expect(rest.since > plan.lines[0].gone && rest.until <= plan.lines[1].appear)
  #expect(plan.rest(2.4) == nil && plan.rest(23.9) == nil)
  let short = Phrase.rows([Phrase("One more", [0.5, 0.8])], from: 1) + Phrase.rows([Phrase("and again", [0.5, 0.8])], from: 8)
  #expect(Plan(Score(width: 900, sheet: Sheet(rows: short, source: "")), width: 900).rest(5) == nil)
}

@Test func lateOrUnrelatedRowsNeverInterruptAWord() {
  let current = Sheet(rows: Timings.lrc("[00:01]A cloud\n[00:30]A blue hill", duration: 40), source: "A")
  let plan = Plan(Score(width: 500, sheet: current, centered: true), width: 500)
  func takeover(_ line: String) -> Double? {
    Sheet(rows: Timings.lrc(line, duration: 40), source: "B").takeover(from: plan, after: 29.8)?.at
  }
  #expect(takeover("[00:29.40]A blue hill") == nil)
  #expect(takeover("[00:29.90]A blue hill") == nil)
  #expect(takeover("[00:30]A different hill") == nil)
  #expect(takeover("[00:30]A blue hill!") == 29.98)
}

@Test func overlappingVoicesPreserveWordStarts() throws {
  let first = LyricRow(tokens: [
    LyricToken(text: "Blue ", start: 1, end: 2.5),
    LyricToken(text: "sky", start: 2.5, end: 4)
  ], exact: true)
  let second = LyricRow(tokens: [LyricToken(text: "Home", start: 3.2, end: 6)], exact: true)
  let score = Score(width: 660, sheet: Sheet(rows: [first, second], source: "Duet"))
  let outgoing = try #require(score.lines.first)
  #expect(outgoing.words.last?.start == 2.5)
  #expect(outgoing.end == 3.2)
  #expect(outgoing.departure == outgoing.tip(at: 3.2))
}
