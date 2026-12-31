import AppKit
import Foundation
import Testing
@testable import Lyridoodle

@Test func playerUnitsAndPrivacy() throws {
  let id = "abcdefghijklmnopqrstuv"
  func spotify(_ uri: String) -> Recording? {
    Player.spotify.recording(title: "Moon", artist: "Ink", duration: 156500, genre: "", album: "Hidden", uri: uri)
  }
  let track = try #require(spotify("spotify:track:" + id))
  #expect(track.duration == 156.5 && track.spotifyID == id)
  #expect(spotify("spotify:episode:" + id) == nil)
  #expect(spotify("spotify:ad:" + id) == nil)
  #expect(spotify("spotify:local:abc") == nil)
  #expect(Player.apple.recording(title: "Moon", artist: "Ink", duration: 156.5, genre: "", album: "", uri: "")?.duration == 156.5)
  for url in [Lookup.search(track), Lookup.backup(track)] {
    #expect(!url.absoluteString.contains(id) && !url.absoluteString.contains("Hidden"))
  }
}

@Test func recordingChoices() throws {
  let song = Recording(title: "Paper", artist: "Pen", duration: 30, album: "Sun", spotifyID: "same")
  let index = Data("""
    {"metadata":[["musicName",["Paper"]],["artists",["Pen"]],["spotifyId",["same"]]],"rawLyricFile":"good.ttml"}
    {"metadata":[["musicName",["Paper"]],["artists",["Pen"]],["spotifyId",["different"]]],"rawLyricFile":"bad.ttml"}
    """.utf8)
  #expect(Lookup.Catalogue(index).files(for: song) == ["good.ttml"])
  let data = Data("""
    [{"trackName":"Paper","artistName":"Pen","albumName":"Night","duration":30,"syncedLyrics":"[00:01]Dots"},
     {"trackName":"Paper","artistName":"Pen","albumName":"Sun","duration":31,"syncedLyrics":"[00:01]Stripes"},
     {"trackName":"Paper","artistName":"Pen","albumName":"Day","duration":36,"syncedLyrics":"[00:01]Tails"}]
    """.utf8)
  let best = try #require(try Lookup.best(data, for: song))
  #expect(best.rows.first?.text == "Stripes")
  #expect(try Lookup.versions(data, for: song).count == 2)
  #expect(try Lookup.versions(data, for: song, manual: true).count == 3)
  let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: dir) }
  let store = Archive(cache: dir.appending(path: "cache"), library: dir.appending(path: "manual"))
  try store.choose(best, for: song)
  var other = song
  other.album = "Night"
  #expect(store.chosen(song) && !store.chosen(other))
  #expect(store.read(song, extra: false)?.rows.first?.text == "Stripes")
  try store.remove(song)
  #expect(store.read(song, extra: false) == nil)
}

@Test func quietMotionKeepsContact() {
  for artist in [Artist.pencil, .brush] {
    var pose = Pose.writer(Cue(index: 0, artist: artist, time: 1, tip: 173, lift: 0.8), clock: 1)
    pose.reduceMotion()
    #expect(abs(pose.center + Pose.nib(artist) - 173) < 0.01)
    #expect(pose.stretch == 0)
  }
}

@Test func compactAndSlow() {
  for shape in Shape.allCases {
    for face in Typeface.all {
      #expect(faults(in: shape.sheet, width: 340, style: Style(family: face.name, size: 18)) == [])
    }
  }
  for gap in [0.3, 2, 5, 8.95, 9, 9.05, 14] {
    let rows = [1.0, 4 + gap].map { LyricRow(tokens: Timings.estimate("Sky", from: $0, to: $0 + 3), exact: true) }
    let score = Score(width: 700, sheet: Sheet(rows: rows, source: "Test"), alone: true)
    if gap <= 5 { #expect(score.solo(0).leave >= score.solo(1).enter - 0.001) }
    if gap >= 9 { #expect(score.solo(0).leave < 6) }
  }
}

@Test @MainActor func playbackLifecycle() async throws {
  let a = Rehearsal.track
  var b = a
  b.title = "Ink"
  let c = Conductor(find: { _, _, _ in nil }, prepareStage: false)
  c.receive(.track(a, position: 1, playing: true, at: 1))
  c.receive(.track(a, position: 2, playing: false, at: 2))
  #expect(c.status == .paused)
  c.receive(.track(b, position: 0, playing: true, at: 3))
  c.receive(.track(a, position: 0, playing: true, at: 4))
  c.use(Rehearsal.sheet, for: a)
  c.receive(.track(a, position: 30, playing: true, at: 5))
  await Task.yield()
  #expect(c.status == .singing(source: "Rehearsal", detail: Rehearsal.sheet.timingDescription))
  c.receive(.stopped)
  #expect(c.song == nil && c.stage == nil && c.resting == nil)
  c.receive(.denied)
  #expect(c.status == .denied)
}

private actor DelayedProvider {
  typealias Reply = @Sendable (Sheet) async -> Void
  var callbacks: [Reply] = []
  func save(_ reply: @escaping Reply) { callbacks.append(reply) }
  func waitFor(_ count: Int) async throws {
    for _ in 0..<200 {
      if callbacks.count >= count { return }
      try await Task.sleep(for: .milliseconds(5))
    }
    throw URLError(.timedOut)
  }
}

@Test @MainActor func delayedResponseAfterRoundTrip() async throws {
  let provider = DelayedProvider()
  let c = Conductor(find: { _, _, early in
    await provider.save(early)
    throw URLError(.notConnectedToInternet)
  }, prepareStage: false)
  let a = Rehearsal.track
  var b = a
  b.title = "Ink"
  for (i, song) in [a,b,a].enumerated() {
    c.receive(.track(song, position: 0, playing: true, at: Double(i)))
    try await provider.waitFor(i + 1)
  }
  let callbacks = await provider.callbacks
  let late = Sheet(rows: Rehearsal.sheet.rows, source: "Wrong recording")
  await callbacks[0](late)
  await callbacks[1](late)
  #expect(c.status != .singing(source: late.source, detail: late.timingDescription))
  await callbacks[2](Rehearsal.sheet)
  #expect(c.status == .singing(source: "Rehearsal", detail: Rehearsal.sheet.timingDescription))
  c.receive(.stopped)
  await callbacks[2](late)
  #expect(c.status == .waiting && c.song == nil)
}

@Test func breathLeavesRoomForOneRow() {
  let rows = [1.0, 5.5].map {
    LyricRow(tokens: Timings.estimate("A pocketful of light", from: $0, to: $0 + 3), exact: true)
  }
  let score = Score(width: 420, sheet: Sheet(rows: rows, source: "Test"))
  let plan = Plan(score, width: 420)
  #expect(score.passes.count == 2)
  #expect(plan.lines[1].drop == nil)
  #expect(plan.alpha(1, 4.95) > 0.85)
}

@Test @MainActor func offlineRecovery() async throws {
  let provider = DelayedProvider()
  let c = Conductor(find: { _, _, early in
    await provider.save(early)
    if await provider.callbacks.count == 1 { throw URLError(.notConnectedToInternet) }
    return Rehearsal.sheet
  }, prepareStage: false, retryDelay: .milliseconds(100))
  defer { c.rest() }
  c.receive(.track(Rehearsal.track, position: 6, playing: true, at: CACurrentMediaTime()))
  try await provider.waitFor(1)
  for _ in 0..<50 where c.status != .offline { try await Task.sleep(for: .milliseconds(1)) }
  #expect(c.status == .offline)
  try await provider.waitFor(2)
  let expected = Conductor.Status.singing(source: "Rehearsal", detail: Rehearsal.sheet.timingDescription)
  for _ in 0..<50 where c.status != expected { try await Task.sleep(for: .milliseconds(2)) }
  #expect(c.status == expected)
}

// Requires a real, visible bottom Dock and a Metal device.
@Test(.enabled(if: ProcessInfo.processInfo.environment["LYRIDOODLE_DOCK_TEST"] == "1"))
@MainActor func seekDuringUpgradeAndStop() async throws {
  _ = NSApplication.shared
  let provider = DelayedProvider()
  let c = Conductor(find: { _, _, early in
    await provider.save(early)
    try await Task.sleep(for: .seconds(45))
    return nil
  })
  defer { c.rest() }
  c.delay = 0
  c.style = Style(family: "Novel")
  let track = Rehearsal.track
  c.receive(.track(track, position: 6, playing: true, at: CACurrentMediaTime()))
  try await provider.waitFor(1)
  let reply = await provider.callbacks[0]
  let early = Sheet(rows: Rehearsal.sheet.rows.map { row in
    LyricRow(tokens: row.tokens, exact: false)
  }, source: "First")
  await reply(early)
  for _ in 0..<500 {
    if c.stage?.plan != nil { break }
    try await Task.sleep(for: .milliseconds(10))
  }
  let plan = try #require(c.stage?.plan)
  #expect(c.isTicking)
  let upgrade = Rehearsal.sheet
  #expect(upgrade.takeover(from: plan, after: 10) != nil)
  await reply(upgrade)
  #expect(c.status == .singing(source: "First", detail: early.timingDescription))
  c.receive(.track(track, position: 21, playing: true, at: CACurrentMediaTime()))
  #expect(c.status == .singing(source: upgrade.source, detail: upgrade.timingDescription))
  let panel = try #require(c.stage?.panel)
  #expect(panel.isVisible)
  c.receive(.stopped)
  for _ in 0..<240 {
    if c.stage == nil { break }
    try await Task.sleep(for: .milliseconds(50))
  }
  #expect(c.stage == nil && !panel.isVisible && !c.isTicking)
  await reply(early)
  #expect(c.status == .waiting && c.song == nil)
}
