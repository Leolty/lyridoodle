import Foundation
import Testing

@testable import Lyridoodle

@Test func lrcTimingAndBreaks() {
  let rows = Timings.lrc(
    """
    [offset:200]
    [00:01.20]<00:01.20>Peach <00:01.72>paws<00:02.20>
    [00:03.20][00:35.20]Catch a plum
    [00:40.20]桃色小脚
    """, duration: 45)
  #expect(rows.count == 4)
  #expect(rows[0].exact)
  #expect(rows[0].tokens[1].start == 1.52)
  #expect(!rows[1].exact)
  #expect(rows[1].end < 10)
  #expect(rows[2].start == 35)
  #expect(rows[3].text == "桃色小脚")
  let s = Score(width: 1400, sheet: Sheet(rows: rows, source: "Test"))
  #expect(s.cue(at: 1.79).index == 0)
  #expect(s.cue(at: 35.8).index == 2)
  #expect(s.cue(at: 80).index == 3)
}

@Test func primaryVocal() {
  let xml = Data(
    """
    <tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div>
    <p begin="00:01.000" end="00:03.000"><span begin="1s" end="1.9s">Peach</span> <span begin="2000ms" end="3s">paws</span><span ttm:role="x-bg"><span begin="2s" end="3s">echo</span></span><span ttm:role="x-translation">旁白</span></p>
    <p begin="5s" end="8s">Catch a plum</p>
    </div></body></tt>
    """.utf8)
  let rows = TTML.read(xml, duration: 10)
  #expect(rows.count == 2)
  #expect(rows[0].text == "Peach paws")
  #expect(rows[0].exact && !rows[1].exact)
  #expect(rows[0].tokens.last?.start == 2)
  #expect(TTML.read(xml, duration: 3).isEmpty)
  #expect(TTML.read(xml, duration: 180).isEmpty)
}
@Test func localVersionChoice() throws {
  let song = Recording(title: "Café + Cake", artist: "Paw & Co", duration: 210)
  let parts = URLComponents(url: Lookup.search(song), resolvingAgainstBaseURL: false)!
  #expect(parts.queryItems?.map(\.name) == ["track_name", "artist_name"])
  #expect(parts.queryItems?.first?.value == song.title)
  #expect(!song.matches("Cafe + Cake (Live)", "Paw & Co"))
  let json = Data(
    """
    [{"trackName":"Café + Cake","artistName":"Paw & Co","duration":254,"syncedLyrics":"[00:01]Wrong length"},
     {"trackName":"Café + Cake (Remix)","artistName":"Paw & Co","duration":210,"syncedLyrics":"[00:01]Wrong version"},
     {"trackName":"Cafe + Cake","artistName":"Paw & Co","duration":211,"syncedLyrics":"[00:01]Blue sugar"}]
    """.utf8)
  #expect(try Lookup.best(json, for: song)?.rows.first?.text == "Blue sugar")
  let index = Data(
    """
    {"metadata":[["musicName",["Cafe + Cake"]],["artists",["Paw & Co"]]],"rawLyricFile":"sample.ttml"}
    {"metadata":[["musicName",["Cafe + Cake"]],["artists",["Paw & Co"]]],"rawLyricFile":"../escape.ttml"}
    """.utf8)
  let catalogue = Lookup.Catalogue(index)
  #expect(catalogue.files(for: song) == ["sample.ttml"])
  #expect(
    catalogue.files(for: Recording(title: "Café + Cake", artist: "Different Artist", duration: 210))
      .isEmpty)
}

@Test func rehearsalAtEverySize() {
  let text = String(repeating: "Blue ink on my paws, ", count: 8)
  let sheet = Sheet(
    rows: [LyricRow(tokens: Timings.estimate(text, from: 1, to: 60), exact: false)], source: "Test")
  for size in [15.0, 22.0, 34.0] {
    let score = Score(width: 485, sheet: sheet, style: Style(size: size))
    #expect(score.lines.count > 1)
    #expect(score.lines.map(\.text).joined() == text)
    for line in score.lines { #expect(line.right <= 485 - Score.margin) }
    for t in stride(from: 0.0, to: 65, by: 0.05) {
      let cue = score.cue(at: t)
      #expect(cue.tip.isFinite && cue.tip <= 485 - Score.margin)
    }
  }
}

@Test func featuredArtistsAndVersions() {
  let track = Recording(
    title: "Silver paws (feat. Paper Bird) ", artist: "Ink, Paper Bird & Kit", duration: 211)
  #expect(track.queries.last?.title == "Silver paws")
  #expect(track.queries.last?.artist == "Ink")
  #expect(track.matches("Silver Paws", "Ink"))
  #expect(!track.matches("Silver Paws (Demo)", "Ink"))
  #expect(!track.matches("Silver Paws", "Paper Bird"))
}
@Test func erasingEnds() {
  let s = Score(width: 1670)
  for t in [11.1, 21.5] {
    let pose = Pose.partner(s.cue(at: t), score: s, clock: t)
    let point = pose.bones()[pose.artist == .pencil ? 22 : 15].end
    #expect(abs(point.y + point.w - 40) < 0.12)
    #expect(abs(pose.center + Double(point.x * cos(pose.yaw)) - pose.eraser) < 0.15)
  }
}
