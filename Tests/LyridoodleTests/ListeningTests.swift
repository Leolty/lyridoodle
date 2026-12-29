import Foundation
import Testing

@testable import Lyridoodle

private actor LibraryFixture {
  var calls = [URL]()
  var first: Sheet?
  let networkDown: Bool
  init(networkDown: Bool = false) { self.networkDown = networkDown }
  func save(_ sheet: Sheet) { first = sheet }
  func fetch(_ url: URL) throws -> Data {
    calls.append(url)
    if url.host == "lrclib.net" {
      if networkDown { throw URLError(.timedOut) }
      return Data(
        #"[{"trackName":"incomplete"},{"trackName":"Tin Boat","artistName":"Apricot","duration":20,"syncedLyrics":"[00:01]My paper sea\n[00:05]A spoon of sky"}]"#
          .utf8)
    }
    if url.lastPathComponent.hasSuffix("jsonl") {
      return Data(
        #"{"metadata":[["musicName",["Tin Boat"]],["artists",["Apricot"]]],"rawLyricFile":"one.ttml"}"#
          .utf8)
    }
    return Data(
      """
        <tt:tt xmlns:tt="http://www.w3.org/ns/ttml"><tt:body><tt:p begin="1s" dur="3s"><tt:span begin="1s" dur="1s">My </tt:span><tt:span begin="2s" dur="1s">paper </tt:span><tt:span begin="3s" dur="1s">sea</tt:span></tt:p><tt:p begin="5s" dur="2s"><tt:span begin="5s" dur="1s">A spoon </tt:span><tt:span begin="6s" dur="1s">of sky</tt:span></tt:p></tt:body></tt:tt>
      """.utf8)
  }
}

@Test func lyricServiceHandoff() async throws {
  let track = Recording(
    title: "Tin Boat (2021 Remaster)", artist: "Apricot", duration: 20, genre: "Private genre")
  for networkDown in [false, true] {
    let fixture = LibraryFixture(networkDown: networkDown)
    let lookup = Lookup(fetch: { try await fixture.fetch($0) })
    let result = try await lookup.resolve(track) { await fixture.save($0) }
    let wordSheet = try #require(result)
    #expect(wordSheet.detailed && wordSheet.source == "AMLL")
    #expect(wordSheet.rows.first?.text == "My paper sea")
    let early = await fixture.first
    if networkDown {
      #expect(early == nil)
    } else {
      let estimated = try #require(early)
      #expect(estimated.source == "LRCLIB")
      #expect(wordSheet.pickup(after: 1.54, replacing: estimated) == 5)
      #expect(wordSheet.pickup(after: 0, replacing: estimated) == 0)
    }
    _ = try await lookup.resolve(track) { _ in
      Issue.record("Cache hit should not trigger a second handoff")
    }
    let calls = await fixture.calls
    #expect(calls.count == 3)
    #expect(calls.first?.host == "lrclib.net")
    #expect(calls.last?.lastPathComponent == "one.ttml")
    #expect(calls.allSatisfy { !$0.absoluteString.contains("Private") })
    #expect(calls.dropFirst().allSatisfy { $0.query == nil })
  }
}

@Test func matchingSafeguards() {
  let original = Recording(
    title: "Tin Boat (feat. Plum) - Live", artist: "Apricot & Plum", duration: 22)
  #expect(original.matches("Tin Boat - Live", "Apricot"))
  #expect(!original.matches("Tin Boat", "Apricot"))
  #expect(!original.matches("Tin Boat - Live", "Apricot & Peach"))
  #expect(!original.matches("Tin Boat - Remix", "Apricot"))
  #expect(Recording.base("Boat - Remastered 2024") == "Boat")
  let first = Timings.lrc("[00:01.0]My <00:01.4>tin <00:01.9>boat<00:02.2>", duration: 8)
  #expect(first.first?.exact == true && first.first?.tokens.count == 3)
}

@Test func uninterruptedMotion() {
  let shell = Sheet(
    rows: Timings.lrc("[00:01]Little porcelain sky\n[00:05]\n[00:32]Cloud in a cup", duration: 40),
    source: "Test")
  let score = Score(width: 1180, sheet: shell)
  let first = score.lines[0]
  for word in first.words.dropFirst() {
    let t = word.start
    let dt = 0.00001
    let left = (first.tip(at: t) - first.tip(at: t - dt)) / dt
    let right = (first.tip(at: t + dt) - first.tip(at: t)) / dt
    #expect(abs(left - right) < 0.01)
  }
  #expect(score.cue(at: 20).tip == first.right)
  #expect(score.cue(at: 31.98).tip > first.right)
  #expect(score.cue(at: 32).index == 1)
  var clock = Playback()
  clock.reset(at: 100)
  let jitter = clock.sample(3.004, at: 103, reset: false)
  #expect(!jitter)
  #expect(clock.position(at: 103) == 3)
  let seek = clock.sample(12, at: 104, reset: false)
  #expect(seek)
  #expect(clock.position(at: 104) == 12)
  #expect(Pose.listening(0.5).opacity == 0)
  #expect(Pose.listening(2.5).opacity == 1)
  #expect(Pose.listening(8.0).opacity == 0)
}

@Test func wholePerformance() throws {
  // Original, synthetic three-minute performance. Alternate quick pickups,
  // continuous passages, an instrumental, and very long clauses.
  let phrases = [
    "A copper penny, a cup of sky, a tiny clock to count the snow",
    "云朵挂在我的鞋带上，月亮躲进了口袋", "Slip", "Our kitchen stars are turning blue",
    "Glow", "Every pocket holds a little lantern for the evening train",
  ]
  var rows = [LyricRow]()
  var t = 0.4
  for i in 0..<60 {
    let beat = [3.6, 4.6, 0.39, 2.8, 0.55, 4.2][i % 6]
    let tokens = Timings.estimate(phrases[i % 6], from: t, to: t + beat)
    rows.append(LyricRow(tokens: tokens, exact: i.isMultiple(of: 3)))
    t += beat + (i == 29 ? 18 : 0.02)
  }
  let sheet = Sheet(rows: rows, source: "Fixture")
  for width in [400.0, 782, 1610] {
    let score = Score(width: width, sheet: sheet, style: Style(family: "Poster", size: 27))
    let text = score.lines.map(\.text).joined().filter { !$0.isWhitespace }
    #expect(text == rows.map(\.text).joined().filter { !$0.isWhitespace })
    for (index, line) in score.lines.enumerated() {
      #expect(line.right <= width - Score.margin)
      #expect(score.cue(at: line.start).index == index)
      guard index > 0, score.lines[index - 1].pass != line.pass else { continue }
      let time = line.start - 0.0001
      let incoming = Pose.relay(score.cue(at: time), score: score, clock: time)
      let active = Pose.writer(score.cue(at: line.start), clock: line.start)
      #expect(incoming.artist == active.artist)
      #expect(abs(incoming.center - active.center) < 0.2)
      #expect(incoming.turn < 0.01)
    }
    for time in stride(from: score.duration, through: 0, by: -0.031) {
      let cue = score.cue(at: time)
      let line = score.lines[cue.index]
      if time < line.end && !(line.x - 0.01...line.right + 0.01).contains(cue.tip) {
        Issue.record("Writer escaped line at \(time) seconds")
        return
      }
    }
  }
}

@Test func breathHoldsThePen() throws {
  let score = Score(
    width: 680,
    sheet: Sheet(
      rows: [
        LyricRow(
          tokens: [
            LyricToken(text: "Blink ", start: 0, end: 0.5),
            LyricToken(text: "twice", start: 4, end: 5),
          ], exact: true)
      ], source: "Fixture"))
  let line = try #require(score.lines.first)
  #expect(line.tip(at: 2) == line.words[0].right)
  #expect(line.breath(at: 2) == 1)
  #expect(line.breath(at: 4) == 0)
  #expect(line.tip(at: 4) == line.words[1].left)
  #expect(line.tip(at: 0.4) < line.tip(at: 0.5))
}

@Test func samplerUsesActualStyles() {
  let samples = Sampler.tracks.map { Style().forSong($0) }
  #expect(samples.map(\.family) == ["Rounded", "Journal", "Novel", "Poster"])
  #expect(samples.map(\.ink) == [0x43D3FF, 0xFFDA61, 0xC3A1FF, 0xFF83AC])
  for face in Style.fonts {
    for size in Style.sizes {
      let style = Style(family: face, size: size)
      let score = Score(
        width: 502, phrases: Sampler.phrases(for: style.font), style: style, centered: true)
      #expect(score.lines.count == 2 && score.passes == 2)
      #expect(score.lines.allSatisfy { $0.x == score.home && $0.right <= 502 - Score.margin })
    }
  }
}
