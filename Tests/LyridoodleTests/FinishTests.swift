import AppKit
import Testing

@testable import Lyridoodle

private let fixtureTrack = Recording(
  title: "Dots + Dashes", artist: "Poppy & Co", duration: 18, genre: "Jazz")
private let testLRC =
  "[00:01.00]<00:01.00>A <00:02.00>painted <00:02.80>window<00:03.50>\n[00:04.00]Clouds in my coat"

@Test func visibleInkOwnsTheWipe() {
  var wipes = 0
  var skips = 0
  for width in [495.0, 810, 1120, 1670] {
    let score = Score(width: width)
    for t in stride(from: 0.0, through: score.duration * 2, by: 0.017) {
      let cue = score.cue(at: t)
      let returning = Pose.relay(cue, score: score, clock: t)
      let ink = cue.wipe(in: score, returning: returning)
      if let i = ink.index {
        #expect(ink.opacity > 0 && ink.edge > score.lines[i].x)
        #expect(score.lines[i].x > score.lines[cue.index].right)
        if returning.erase > 0.9 { wipes += 1 }
      } else {
        if cue.oldIndex != nil && cue.passAge < 0.8 { skips += 1 }
        if returning.erase > 0 {
          Issue.record("Erasing hidden ink at \(t)")
          return
        }
      }
    }
  }
  #expect(wipes > 20 && skips > 20)
}
@Test func boundariesBelongToWords() throws {
  let rows = Timings.lrc(testLRC, duration: 18)
  let score = Score(width: 820, sheet: Sheet(rows: rows, source: "Local"))
  let line = try #require(score.lines.first)
  let a = line.words[0]
  #expect(a.right < line.words[1].left)
  #expect(line.tip(at: 2) == line.words[1].left)
  #expect(line.tip(at: 1.76) < a.right)
  #expect(!rows[0].estimatedEnd)
  let open = Timings.lrc(
    "[00:01.00]<00:01.00>A <00:02.00>window\n[00:04.80]Cup of sky", duration: 18)
  #expect(open.first?.estimatedEnd == true)
  #expect(open.first?.end == 4.8)
  let coarse = Timings.lrc("[00:01.00]<00:01.00>All in a single span", duration: 15)
  #expect(coarse.first?.exact == false)
}
@Test @MainActor func shortIntrosGiveWayToVocals() {
  for first in [0.0, 0.6, 1.5, 1.6, 2.5, 4, 16] {
    #expect(Opening.opacity(first, first: first) == 0)
    #expect(Opening.opacity(max(0, first - 0.65), first: first) == 0)
    #expect(Opening.opacity(0.55, first: first) == (first < 1.6 ? 0 : 1))
    #expect(Opening.opacity(4, first: first) == 0)
  }
}
@Test func washAndAlbumPaint() throws {
  let fallback = Style(album: true).forSong(fixtureTrack)
  let source = Array(repeating: [204, 42, 70, 255] as [UInt8], count: 64).flatMap { $0 }
  let ink = try #require(Pigment.palette(source))
  #expect(Pigment.palette(Array(repeating: UInt8(255), count: 1024)) == nil)
  let style = Style(album: true).forSong(fixtureTrack, cover: ink)
  #expect(style.tint(at: 0) == ink.first && style.tint(at: 1) == ink.last)
  #expect(style.tint(at: 0.5) != ink.first)
  #expect(fallback.ink == Style.colors[fixtureTrack.paletteIndex].1)
  #expect(Style(automatic: false, album: true).forSong(fixtureTrack, cover: ink).endInk == nil)
  let old = try JSONDecoder().decode(
    Style.self, from: Data(#"{"family":"Novel","size":22,"ink":12820991,"automatic":false}"#.utf8))
  #expect(old.forSong(fixtureTrack).ink == old.ink)
  #expect(Style(assignments: ["Jazz": "Verse"]).forSong(fixtureTrack).family == "Verse")
}
@Test func localAndCachedLyrics() throws {
  let tmp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: tmp) }
  let store = Archive(
    cache: tmp.appending(path: "transient"), library: tmp.appending(path: "saved"))
  let local = try #require(Archive.parse(Data(testLRC.utf8), duration: 18, source: "Local"))
  let extra = Sheet(rows: local.rows, source: "LyricsDB")
  try store.store(extra, for: fixtureTrack)
  #expect(store.read(fixtureTrack, extra: false) == nil)
  #expect(store.read(fixtureTrack, extra: true)?.source == "LyricsDB")
  try store.store(local, for: fixtureTrack, manual: true)
  #expect(store.read(fixtureTrack, extra: true)?.source == "Local")
  try store.remove(fixtureTrack)
  #expect(!store.imported(fixtureTrack))
  #expect(Archive.parse(Data("[99:00]Too late".utf8), duration: 18, source: "Local") == nil)
}
@Test func backupRespectsConsentAndMetadata() async throws {
  for allow in [true, false] {
    let lookup = Lookup(fetch: { url in
      if url.host == "lrclib.net" { return Data("[]".utf8) }
      if url.lastPathComponent.hasSuffix("jsonl") {
        return Data(#"{"metadata":[["musicName",["Other"]]],"rawLyricFile":"other.ttml"}"#.utf8)
      }
      #expect(allow)
      let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
      #expect(fields.map(\.name) == ["title", "artist", "format"])
      #expect(fields.first?.value == fixtureTrack.title)
      return Data(
        "<tt><body><p begin='1s' end='4s'><span begin='1s' end='2s'>My </span><span begin='2s' end='4s'>ink</span></p></body></tt>"
          .utf8)
    })
    let answer = try await lookup.resolve(fixtureTrack, extra: allow) { _ in }
    #expect(answer?.source == (allow ? "LyricsDB" : nil))
  }
}
@Test @MainActor func pigmentCanRewindAndFinish() throws {
  let score = Score(width: 740)
  let line = score.lines[0]
  for who in [Artist.pencil, .brush] {
    let letters = Lettering(line, font: score.font, scale: 2, style: Style(), artist: who)
    letters.show(fill: line.x + 32, opacity: 1, time: 0.35)
    let edge = try #require(letters.color.mask as? CAShapeLayer)
    let delta = abs(edge.position.x - 32 - letters.pad)
    #expect(delta < 0.01)
    #expect(edge.path != nil)
    letters.show(fill: line.right, opacity: 1)
    #expect(letters.color.mask == nil && !letters.color.isHidden)
    letters.show(fill: -.infinity, opacity: 0.7)
    #expect(letters.color.isHidden)
    letters.show(fill: line.x + 32, opacity: 1, time: 0.35)
    #expect(letters.color.mask === edge)
  }
}
