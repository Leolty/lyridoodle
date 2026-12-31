import CryptoKit
import Foundation

/// Keep imports separate from disposable, expiring network matches.
/// Never put a title, artist or user-supplied path in a file name.
struct Archive: Sendable {
  /// The source of a file chosen by hand.
  static let own = "Your file"
  var cache = URL.cachesDirectory.appending(path: "com.leoii22.Lyridoodle/Timed-v2")
  var library = URL.applicationSupportDirectory.appending(path: "Lyridoodle/Imports")
  private func url(_ song: Recording, in folder: URL) -> URL {
    // Older downloads may have been matched against different guest credits.
    // Keep the identity of user imports stable across the stricter matcher.
    let scope = [song.spotifyID, Recording.normalized(song.album)].joined(separator: "\u{0}")
    let version = folder == library ? "" : "credits-v3\u{0}" + scope + "\u{0}"
    let key = version + [song.title, song.artist, String(song.duration.rounded())].joined(separator: "\u{0}")
    return folder.appending(
      path: SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined())
  }
  private var choices: URL { library.appending(path: "Choices") }
  func chosen(_ song: Recording) -> Bool {
    FileManager.default.fileExists(atPath: url(song, in: choices).path)
  }
  func choose(_ sheet: Sheet, for song: Recording) throws {
    try FileManager.default.createDirectory(at: choices, withIntermediateDirectories: true)
    try JSONEncoder().encode(sheet).write(to: url(song, in: choices), options: .atomic)
  }
  func imported(_ song: Recording) -> Bool {
    FileManager.default.fileExists(atPath: url(song, in: library).path)
  }
  func remove(_ song: Recording) throws {
    try FileManager.default.removeItem(at: url(song, in: imported(song) ? library : choices))
  }
  static func lifetime(_ sheet: Sheet, extra: Bool) -> TimeInterval {
    sheet.complete ? 7 * 86400 : (extra ? 600 : 3600)
  }
  func read(_ song: Recording, extra: Bool) -> Sheet? {
    let manual = imported(song) || chosen(song)
    let file = url(song, in: imported(song) ? library : manual ? choices : cache)
    guard let data = try? Data(contentsOf: file), data.count < 4_000_000,
      let sheet = try? JSONDecoder().decode(Sheet.self, from: data), !sheet.rows.isEmpty,
      sheet.rows.allSatisfy({ !$0.tokens.isEmpty && $0.start >= 0 && $0.end > $0.start }),
      extra || sheet.source != "LyricsDB"
    else { return nil }
    if !manual {
      let lifetime = Self.lifetime(sheet, extra: false)
      guard
        let age = try? file.resourceValues(forKeys: [.contentModificationDateKey])
          .contentModificationDate,
        -age.timeIntervalSinceNow < lifetime
      else { return nil }
    }
    return sheet
  }
  func store(_ sheet: Sheet, for song: Recording, manual: Bool = false) throws {
    let folder = manual ? library : cache
    let manager = FileManager.default
    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
    try JSONEncoder().encode(sheet).write(to: url(song, in: folder), options: .atomic)
    if !manual { prune() }
  }
  func prune() {
    let manager = FileManager.default
    guard let files = try? manager.contentsOfDirectory(
        at: cache, includingPropertiesForKeys: [.contentModificationDateKey])
    else { return }
    let dates = files.compactMap { file -> (URL, Date)? in
      guard
        let date = try? file.resourceValues(forKeys: [.contentModificationDateKey])
          .contentModificationDate
      else { return nil }
      return (file, date)
    }.sorted { $0.1 > $1.1 }
    for (i, item) in dates.enumerated() where i >= 80 || -item.1.timeIntervalSinceNow > 7 * 86400 {
      try? manager.removeItem(at: item.0)
    }
  }

  static func parse(_ data: Data, duration: Double, source: String) -> Sheet? {
    guard data.count < 2_000_000 else { return nil }
    let text = String(decoding: data, as: UTF8.self).trimmingCharacters(
      in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{feff}")))
    let rows =
      text.hasPrefix("<")
      ? TTML.read(data, duration: duration) : Timings.lrc(text, duration: duration)
    guard !rows.isEmpty, rows.count < 3000 else { return nil }
    return Sheet(rows: rows, source: source)
  }
}
