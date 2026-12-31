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

@Test func featuredArtistsAndVersions() {
  let track = Recording(
    title: "Silver paws (feat. Paper Bird) ", artist: "Ink, Paper Bird & Kit", duration: 211)
  #expect(track.queries.last?.title == "Silver paws")
  #expect(track.queries.last?.artist == "Ink")
  #expect(track.matches("Silver Paws", "Ink"))
  #expect(!track.matches("Silver Paws (Demo)", "Ink"))
  #expect(!track.matches("Silver Paws", "Paper Bird"))
}

private actor Library {
  private(set) var calls = [URL]()
  private(set) var early: Sheet?
  let networkDown: Bool
  init(networkDown: Bool = false) { self.networkDown = networkDown }
  func save(_ sheet: Sheet) { early = sheet }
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

@Test(arguments: [false, true]) func twoSourcesAtOnce(networkDown: Bool) async throws {
  let track = Recording(
    title: "Tin Boat (2021 Remaster)", artist: "Apricot", duration: 20, genre: "Private genre")
  let library = Library(networkDown: networkDown)
  let lookup = Lookup(fetch: { url in
    if url.lastPathComponent.hasSuffix("ttml") { try await Task.sleep(for: .milliseconds(50)) }
    return try await library.fetch(url)
  })
  let found = try #require(try await lookup.resolve(track) { await library.save($0) })
  #expect(found.complete && found.source == "AMLL" && found.rows.first?.text == "My paper sea")
  // Lines are there first, and the time of every word a little later.
  #expect(await library.early?.source == (networkDown ? nil : "LRCLIB"))
  _ = try await lookup.resolve(track) { _ in Issue.record("Asked twice for the same song") }
  let calls = await library.calls
  #expect(calls.count == 3)
  // Only the title and the artist leave the Mac, and only for the search.
  #expect(calls.allSatisfy { !$0.absoluteString.contains("Private") })
  #expect(calls.filter { $0.host != "lrclib.net" }.allSatisfy { $0.query == nil })
}

@Test(arguments: [true, false]) func lyricsDBOnlyWhenAllowed(_ allow: Bool) async throws {
  let track = Recording(title: "Dots + Dashes", artist: "Poppy & Co", duration: 18, genre: "Jazz")
  let lookup = Lookup(fetch: { url in
    if url.host == "lrclib.net" { return Data("[]".utf8) }
    if url.lastPathComponent.hasSuffix("jsonl") {
      return Data(#"{"metadata":[["musicName",["Other"]]],"rawLyricFile":"other.ttml"}"#.utf8)
    }
    #expect(allow)
    let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    #expect(fields.map(\.name) == ["title", "artist", "format"])
    #expect(fields.first?.value == track.title)
    return Data(
      "<tt><body><p begin='1s' end='4s'><span begin='1s' end='2s'>My </span><span begin='2s' end='4s'>ink</span></p></body></tt>"
        .utf8)
  })
  let answer = try await lookup.resolve(track, extra: allow) { _ in }
  #expect(answer?.source == (allow ? "LyricsDB" : nil))
}

@Test func matchingSafeguards() {
  let original = Recording(
    title: "Tin Boat (feat. Plum) - Live", artist: "Apricot & Plum", duration: 22)
  #expect(original.matches("Tin Boat - Live", "Apricot"))
  #expect(!original.matches("Tin Boat", "Apricot"))
  #expect(!original.matches("Tin Boat - Live", "Apricot & Peach"))
  #expect(!original.matches("Tin Boat - Remix", "Apricot"))
  #expect(Recording.base("Boat - Remastered 2024") == "Boat")
}

@Test func wordsAndEstimates() throws {
  let sung = Timings.lrc("[00:01.0]My <00:01.4>tin <00:01.9>boat<00:02.2>", duration: 8)
  #expect(sung.first?.exact == true && sung.first?.tokens.count == 3)
  let open = Timings.lrc(
    "[00:01.00]<00:01.00>A <00:02.00>window\n[00:04.80]Cup of sky", duration: 18)
  #expect(open.first?.estimatedEnd == true && (2.3...4.8).contains(open.first?.end ?? 0))
  // One stamp for a whole phrase is only the time of a line.
  #expect(Timings.lrc("[00:01.00]<00:01.00>All in a single span", duration: 15).first?.exact == false)
}

@Test func linesByManyHands() {
  // A translation with the same time, a blank with no time to sing, and two
  // lines on top of each other.
  let rows = Timings.lrc(
    "[00:01.00]Paper sea\n[00:01.00]Mer de papier\n[00:05.00]A spoon of sky\n[00:05.10]\n[00:20.00]One\n[00:20.10]and two\n[00:24.00]Three",
    duration: 40)
  #expect(rows.map(\.text) == ["Paper sea", "A spoon of sky", "One and two", "Three"])
  #expect(rows[1].end - rows[1].start > 1.5)
}

@Test func paceOfTheSong() {
  func song(_ every: Double) -> [LyricRow] {
    let text = (0..<12).map {
      String(format: "[%02d:%05.2f]A little boat of paper", Int(Double($0) * every) / 60,
        (Double($0) * every).truncatingRemainder(dividingBy: 60))
    }
    return Timings.lrc(text.joined(separator: "\n") + "\n[05:00.00]The end", duration: 330)
  }
  // The same words last longer in a slow song, also before a pause.
  let slow = song(8)[11], fast = song(1.7)[11]
  #expect(slow.end - slow.start > 6 && fast.end - fast.start < 3)
}

@Test func filesOfYourOwn() throws {
  let track = Recording(title: "Dots + Dashes", artist: "Poppy & Co", duration: 18)
  let text = Data("[00:01.00]<00:01.00>A <00:02.00>window<00:03.00>\n[00:04.00]Clouds in my coat".utf8)
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let store = Archive(cache: folder.appending(path: "cache"), library: folder.appending(path: "own"))
  let own = try #require(Archive.parse(text, duration: 18, source: Archive.own))
  try store.store(Sheet(rows: own.rows, source: "LyricsDB"), for: track)
  #expect(store.read(track, extra: false) == nil)
  #expect(store.read(track, extra: true)?.source == "LyricsDB")
  try store.store(own, for: track, manual: true)
  #expect(store.read(track, extra: true)?.source == Archive.own)
  try store.remove(track)
  #expect(!store.imported(track))
  #expect(Archive.parse(Data("[99:00]Too late".utf8), duration: 18, source: "Test") == nil)
}

/// Two versions, the same title and length, other words.
@Test func aGuestMakesAnotherVersion() throws {
  let alone = Recording(title: "Tin boat", artist: "Apricot", duration: 203.5)
  let both = Recording(title: "Tin boat featuring plum tart", artist: "Apricot & Plum Tart", duration: 203.9)
  #expect(Recording.guests(both.title, both.artist) == ["plumtart"])
  #expect(Recording.guests("Tin boat (feat. Plum Tart)", "Apricot") == ["plumtart"])
  #expect(Recording.guests(alone.title, alone.artist).isEmpty)
  #expect(both.headline == "Tin boat")
  #expect(alone.headline == "Tin boat")
  #expect(Recording(title: "Tin boat (feat. Plum Tart)", artist: "Apricot & Plum Tart", duration: 1).headline == "Tin boat")
  #expect(Recording(title: "Tin boat (feat. Plum Tart)", artist: "Apricot", duration: 1).headline == "Tin boat (feat. Plum Tart)")
  let json = Data(
    #"""
    [{"trackName":"Tin boat featuring plum tart","artistName":"Apricot","duration":203.5,"syncedLyrics":"[00:01.00]With you\n[00:09.00]Again"},
     {"trackName":"Tin boat","artistName":"Apricot","duration":204,"syncedLyrics":"[00:01.00]On my own\n[00:09.00]Again"}]
    """#.utf8)
  #expect(try Lookup.best(json, for: alone)?.rows.first?.text == "On my own")
  #expect(try Lookup.best(json, for: both)?.rows.first?.text == "With you")
}

@Test func rejectTheOnlyHitWhenTheGuestIsWrong() throws {
  let track = Recording(title: "Tin Boat (feat. Plum)", artist: "Apricot", duration: 20)
  let json = Data(#"[{"trackName":"Tin Boat","artistName":"Apricot","duration":20,"syncedLyrics":"[00:01]A cloud"}]"#.utf8)
  #expect(try Lookup.best(json, for: track) == nil)
  let raw = Data(#"{"metadata":[["musicName",["Tin Boat"]],["artists",["Apricot"]]],"rawLyricFile":"one.ttml"}"#.utf8)
  #expect(Lookup.Catalogue(raw).files(for: track).isEmpty)
  #expect(track.needsVersionCheck)
  #expect(track.sameVersion("Tin Boat", "Apricot & Plum"))
}

@Test(arguments: [true, false]) func completeTimingCancelsSlowProvider(_ amllFirst: Bool) async throws {
  let song = Recording(title: "Tin Boat", artist: "Apricot", duration: 20)
  let library = Library()
  let lookup = Lookup(fetch: { url in
    let lrclib = url.host == "lrclib.net"
    if lrclib == amllFirst {
      try await Task.sleep(for: .seconds(2))
      Issue.record("The slow provider should have been cancelled")
    }
    if lrclib {
      return Data(#"[{"trackName":"Tin Boat","artistName":"Apricot","duration":20,"syncedLyrics":"[00:01]<00:01>My <00:02>cloud<00:04>"}]"#.utf8)
    }
    return try await library.fetch(url)
  })
  let answer = try await lookup.resolve(song) { _ in }
  #expect(answer?.source == (amllFirst ? "AMLL" : "LRCLIB"))
}

@Test func cachedLinesSurviveAnOfflineUpgrade() async throws {
  let song = Recording(title: "Tin Boat", artist: "Apricot", duration: 20)
  let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let archive = Archive(cache: folder, library: folder.appending(path: "own"))
  let lines = Sheet(rows: Timings.lrc("[00:01]My paper sea", duration: 20), source: "LRCLIB")
  try archive.store(lines, for: song)
  let library = Library()
  let lookup = Lookup(archive: archive, fetch: { _ in throw URLError(.notConnectedToInternet) })
  let result = try await lookup.resolve(song, extra: true) { await library.save($0) }
  #expect(await library.early?.source == "LRCLIB")
  #expect(result?.source == "LRCLIB")
}

@Test func singleUnspacedPhraseIsEstimated() {
  let rows = Timings.lrc("[00:01]<00:01>小狗画月亮<00:05>", duration: 12)
  #expect(rows.first?.exact == false)
  #expect(rows.first?.tokens.count == 5)
}
