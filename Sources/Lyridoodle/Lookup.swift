import Foundation

struct LibraryRecord: Decodable {
  let trackName: String
  let artistName: String
  let duration: Double?
  let syncedLyrics: String?
  var albumName: String?
}

actor Lookup {
  static let shared = Lookup()
  static let repository = "https://raw.githubusercontent.com/amll-dev/amll-ttml-db/main/"
  private let session: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.urlCache = nil
    c.httpShouldSetCookies = false
    c.timeoutIntervalForRequest = 7
    c.timeoutIntervalForResource = 12
    c.httpAdditionalHeaders = ["User-Agent": "Lyridoodle (macOS)"]
    return URLSession(configuration: c)
  }()
  typealias Fetch = @Sendable (URL) async throws -> Data
  private let fetch: Fetch?
  init(archive: Archive? = nil, fetch: Fetch? = nil) {
    self.fetch = fetch
    self.archive = archive ?? (fetch == nil ? Archive() : nil)
  }
  private var index: Catalogue?
  private var cache: [(Recording, Sheet, Bool, Date)] = []
  private var blockedUntil = [String: Date]()
  private let archive: Archive?
  func forget(_ song: Recording) { cache.removeAll { $0.0 == song } }

  static let backupHost = "lyricsdb.kollod.dev"
  static func backup(_ r: Recording) -> URL {
    var parts = URLComponents(string: "https://\(backupHost)/api/lyrics/fuzzy")!
    parts.queryItems = [
      URLQueryItem(name: "title", value: r.title), URLQueryItem(name: "artist", value: r.artist),
      URLQueryItem(name: "format", value: "ttml"),
    ]
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(
      of: "+", with: "%2B")
    return parts.url!
  }

  static func search(_ r: Recording) -> URL {
    var parts = URLComponents(string: "https://lrclib.net/api/search")!
    parts.queryItems = [
      URLQueryItem(name: "track_name", value: r.title),
      URLQueryItem(name: "artist_name", value: r.artist),
    ]
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(
      of: "+", with: "%2B")
    return parts.url!
  }
  struct Choice: Sendable {
    let credit: String
    let album: String
    let seconds: Double?
    let sheet: Sheet
  }

  static func best(_ data: Data, for song: Recording) throws -> Sheet? {
    let choices = try versions(data, for: song)
    let album = Recording.normalized(song.album)
    let exact = choices.filter { !album.isEmpty && Recording.normalized($0.album) == album }
    var best: Sheet?
    for choice in exact.isEmpty ? choices : exact {
      if let best, !choice.sheet.improves(best) { continue }
      best = choice.sheet
    }
    return best
  }

  static func versions(_ data: Data, for song: Recording, manual: Bool = false) throws -> [Choice] {
    // Ignore an incomplete record without losing the other hits.
    struct Hit: Decodable {
      let record: LibraryRecord?
      init(from decoder: Decoder) throws { record = try? LibraryRecord(from: decoder) }
    }
    let records = try JSONDecoder().decode([Hit].self, from: data).compactMap(\.record)
    let candidates = records.filter { record in
      guard let seconds = record.duration, abs(seconds - song.duration) <= (manual ? 8 : 2.5),
        record.syncedLyrics != nil
      else { return false }
      return song.sameVersion(record.trackName, record.artistName)
    }.sorted {
      abs(($0.duration ?? 0) - song.duration) < abs(($1.duration ?? 0) - song.duration)
    }
    var choices: [Choice] = []
    for item in candidates {
      let rows = Timings.lrc(item.syncedLyrics ?? "", duration: song.duration)
      guard !rows.isEmpty else { continue }
      let sheet = Sheet(rows: rows, source: "LRCLIB")
      choices.append(Choice(credit: item.artistName, album: item.albumName ?? "", seconds: item.duration, sheet: sheet))
    }
    return choices
  }

  func alternatives(_ song: Recording) async throws -> [Choice] {
    var choices: [Choice] = []
    var failed = false
    for query in song.queries {
      try Task.checkCancellation()
      do {
        let data = try await get(Self.search(query))
        guard !data.isEmpty else { continue }
        choices += try Self.versions(data, for: song, manual: true)
      } catch { failed = true }
    }
    try Task.checkCancellation()
    let other = await catalogued(song, all: true)
    try Task.checkCancellation()
    choices += other.sheets.map { Choice(credit: song.artist, album: "", seconds: nil, sheet: $0) }
    if choices.isEmpty && (failed || other.failed) { throw URLError(.cannotLoadFromNetwork) }
    var seen = Set<Data>()
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return try choices.filter { seen.insert(try encoder.encode($0.sheet.rows)).inserted }
  }

  // AMLL is indexed by ID. Match its public catalogue locally, then request
  // the database's own file name. No Apple Music identifiers leave this Mac.
  struct Catalogue {
    private struct Entry {
      let file: String
      let names, artists, albums, spotify: [String]
    }
    private var titles = [String: [Entry]]()

    init(_ data: Data) {
      for line in data.split(separator: 10).reversed() {
        if Task.isCancelled { break }
        autoreleasepool {
          guard let dict = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
            let fields = dict["metadata"] as? [[Any]], let file = dict["rawLyricFile"] as? String,
            file.range(of: #"^[a-zA-Z0-9_-]+\.ttml$"#, options: .regularExpression) != nil
          else { return }
          func values(_ key: String) -> [String] {
            fields.first { $0.first as? String == key }?.last as? [String] ?? []
          }
          let entry = Entry(file: file, names: values("musicName"), artists: values("artists"),
                            albums: values("album"), spotify: values("spotifyId"))
          for key in Set(values("musicName").map({ Recording.normalized(Recording.base($0)) }))
          where !key.isEmpty {
            titles[key, default: []].append(entry)
          }
        }
      }
    }

    func files(for song: Recording) -> [String] {
      let key = Recording.normalized(Recording.base(song.title))
      let matches = titles[key] ?? []
      let compatible = matches.filter { item in
        if !song.spotifyID.isEmpty && !item.spotify.isEmpty && !item.spotify.contains(song.spotifyID) { return false }
        let credit = item.artists.joined(separator: ", ")
        return item.names.contains { song.sameVersion($0, credit) }
      }
      let identified = compatible.filter { !song.spotifyID.isEmpty && $0.spotify.contains(song.spotifyID) }
      let album = Recording.normalized(song.album)
      let editions = compatible.filter { !$0.albums.isEmpty && !album.isEmpty && $0.albums.map(Recording.normalized).contains(album) }
      let ranked = !identified.isEmpty ? identified : editions.isEmpty ? compatible : editions
      return ranked.prefix(3).map(\.file)
    }
  }

  private func get(_ url: URL) async throws -> Data {
    try Task.checkCancellation()
    if let fetch { return try await fetch(url) }
    let host = url.host ?? ""
    if let retry = blockedUntil[host], retry > Date() { throw URLError(.resourceUnavailable) }
    let (data, res) = try await session.data(from: url)
    if let response = res as? HTTPURLResponse {
      if response.statusCode == 404 { return Data() }
      if host == Self.backupHost {
        if response.value(forHTTPHeaderField: "X-Lyrics-Timing-Reliable") == "false" {
          return Data()
        }
        if let raw = response.value(forHTTPHeaderField: "X-Match-Score"),
          let confidence = Double(raw), confidence < 0.8
        {
          return Data()
        }
      }
      if response.statusCode == 429 {
        let wait = Double(response.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60
        blockedUntil[host] = Date().addingTimeInterval(max(1, wait) + 0.5)
      }
    }
    guard let http = res as? HTTPURLResponse, http.statusCode == 200, data.count < 32_000_000 else {
      throw URLError(.badServerResponse)
    }
    return data
  }
  private struct ResultSet: Sendable {
    var sheets: [Sheet] = []
    var failed = false
  }

  private func library(_ song: Recording) async -> ResultSet {
    do {
      for (attempt, query) in song.queries.enumerated() {
        if attempt != 0 && fetch == nil { try await Task.sleep(for: .milliseconds(225)) }
        let data = try await get(Self.search(query))
        if !data.isEmpty, let hit = try Self.best(data, for: song) {
          return ResultSet(sheets: [hit])
        }
      }
      return ResultSet()
    } catch { return ResultSet(failed: true) }
  }

  func resolve(_ song: Recording, extra: Bool = false, early: @Sendable (Sheet) async -> Void)
    async throws -> Sheet?
  {
    try Task.checkCancellation()
    cache.removeAll { $0.3 <= Date() }
    if let archive, archive.imported(song) || archive.chosen(song),
       let manual = archive.read(song, extra: extra) { return manual }
    if let hit = cache.first(where: { $0.0 == song && $0.2 == extra }) { return hit.1 }
    var answer: Sheet?
    var fromDisk = false
    if let saved = archive?.read(song, extra: extra) {
      if !extra || saved.source == "LyricsDB" || saved.complete {
        return saved
      }
      answer = saved
      fromDisk = true
      await early(saved)
    }

    // Publish usable lyrics in arrival order. A complete match ends the race.
    var failed = false
    try await withThrowingTaskGroup(of: ResultSet.self) { group in
      group.addTask { await self.library(song) }
      group.addTask { await self.catalogued(song) }
      for try await result in group {
        try Task.checkCancellation()
        failed = failed || result.failed
        for candidate in result.sheets {
          if let answer, !candidate.improves(answer) { continue }
          answer = candidate
          fromDisk = false
          if candidate.complete {
            group.cancelAll()
            return
          }
          await early(candidate)
        }
      }
    }
    try Task.checkCancellation()
    if extra && !song.needsVersionCheck && answer?.complete != true {
      do {
        let data = try await get(Self.backup(song))
        if let next = Archive.parse(data, duration: song.duration, source: "LyricsDB"),
          let last = next.rows.last, last.end <= song.duration + 1.5,
          song.duration - last.end < max(38, song.duration * 0.24),
          answer.map({ next.improves($0) }) ?? true
        {
          answer = next
          fromDisk = false
        }
      } catch { failed = true }
    }
    try Task.checkCancellation()
    if let answer {
      if !fromDisk && (!failed || answer.detailed) {
        let expiry = Date().addingTimeInterval(Archive.lifetime(answer, extra: extra))
        cache.insert((song, answer, extra, expiry), at: 0)
        try? archive?.store(answer, for: song)
      }
      if cache.count > 6 { cache.removeLast() }
    } else if failed {
      throw URLError(.cannotLoadFromNetwork)
    }
    return answer
  }

  /// Word timing from the AMLL database, and whether it could be reached.
  private func catalogued(_ song: Recording, all: Bool = false) async -> ResultSet {
    do {
      if index == nil {
        let raw = try await catalogue()
        // A few megabytes of names. Read them away from the other request.
        try Task.checkCancellation()
        let loading = Task.detached(priority: .userInitiated) { Catalogue(raw) }
        let built = await withTaskCancellationHandler {
          await loading.value
        } onCancel: {
          loading.cancel()
        }
        try Task.checkCancellation()
        index = built
      }
    } catch { return ResultSet(failed: true) }
    var sheets = [Sheet]()
    var failed = false
    for file in index?.files(for: song) ?? [] {
      guard let data = try? await get(URL(string: Self.repository + "raw-lyrics/" + file)!) else {
        failed = true
        continue
      }
      let rows = TTML.read(data, duration: song.duration)
      guard !rows.isEmpty else { continue }
      let sheet = Sheet(rows: rows, source: "AMLL")
      sheets.append(sheet)
      if !all && sheet.complete { break }
    }
    return ResultSet(sheets: sheets, failed: failed)
  }
  /// The list of songs is kept for a day.
  private func catalogue() async throws -> Data {
    let url = URL(string: Self.repository + "metadata/raw-lyrics-index.jsonl")!
    let file = URL.cachesDirectory.appending(path: "com.leoii22.Lyridoodle/AMLL.jsonl")
    let kept = fetch == nil ? try? Data(contentsOf: file) : nil
    let stamp = try? file.resourceValues(forKeys: [.contentModificationDateKey])
      .contentModificationDate
    if let kept, let stamp, -stamp.timeIntervalSinceNow < 86400 { return kept }
    do {
      let raw = try await get(url)
      guard !raw.isEmpty else { throw URLError(.badServerResponse) }
      if fetch == nil {
        try? FileManager.default.createDirectory(
          at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? raw.write(to: file, options: .atomic)
      }
      return raw
    } catch {
      // An old list is better than none.
      if let kept { return kept }
      throw error
    }
  }
}
