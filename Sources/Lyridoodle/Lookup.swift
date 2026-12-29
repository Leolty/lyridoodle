import Foundation

struct LibraryRecord: Decodable {
  let trackName: String
  let artistName: String
  let duration: Double?
  let syncedLyrics: String?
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
    c.httpAdditionalHeaders = ["User-Agent": "Lyridoodle/0.1 (macOS)"]
    return URLSession(configuration: c)
  }()
  private var index: Catalogue?
  private var cache: [(Recording, Sheet)] = []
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
  static func best(_ data: Data, for song: Recording) throws -> Sheet? {
    let records = try JSONDecoder().decode([LibraryRecord].self, from: data)
    let candidates = records.filter { record in
      guard let seconds = record.duration, abs(seconds - song.duration) <= 2.5,
        record.syncedLyrics != nil
      else { return false }
      return song.matches(record.trackName, record.artistName)
    }.sorted { abs(($0.duration ?? 0) - song.duration) < abs(($1.duration ?? 0) - song.duration) }
    var fallback: Sheet?
    for item in candidates {
      let rows = Timings.lrc(item.syncedLyrics ?? "", duration: song.duration)
      guard !rows.isEmpty else { continue }
      let sheet = Sheet(rows: rows, source: "LRCLIB")
      if sheet.detailed { return sheet }
      if fallback == nil { fallback = sheet }
    }
    return fallback
  }

  // AMLL is indexed by ID. Match its public catalogue locally, then request
  // the database's own file name. No Apple Music identifiers leave this Mac.
  struct Catalogue {
    private struct Entry {
      let file: String
      let artists: [String]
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
          let entry = Entry(file: file, artists: values("artists"))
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
      return matches.lazy.filter { item in
        item.artists.contains { song.matches(song.title, $0) }
      }.prefix(3).map(\.file)
    }
  }

  private func get(_ url: URL) async throws -> Data {
    try Task.checkCancellation()
    let (data, res) = try await session.data(from: url)
    guard let http = res as? HTTPURLResponse, http.statusCode == 200, data.count < 32_000_000 else {
      throw URLError(.badServerResponse)
    }
    return data
  }
  func resolve(_ song: Recording, early: @Sendable (Sheet) async -> Void) async throws -> Sheet? {
    if let hit = cache.first(where: { $0.0 == song }) { return hit.1 }
    var answer: Sheet?
    var failed = false
    for query in song.queries {
      do { answer = try Self.best(try await get(Self.search(query)), for: song) } catch {
        failed = true
      }
      if answer != nil { break }
    }
    try Task.checkCancellation()
    if let answer, !answer.detailed { await early(answer) }
    if answer?.detailed != true {
      do {
        if index == nil {
          let raw = try await get(URL(string: Self.repository + "metadata/raw-lyrics-index.jsonl")!)
          let catalogue = Catalogue(raw)
          try Task.checkCancellation()
          index = catalogue
        }
        let files = index?.files(for: song) ?? []
        for file in files {
          guard let data = try? await get(URL(string: Self.repository + "raw-lyrics/" + file)!)
          else {
            failed = true
            continue
          }
          let rows = TTML.read(data, duration: song.duration)
          guard !rows.isEmpty else { continue }
          if let answer {
            // Reject a differently paced cover or cut. Last vocals need not end
            // at track duration, so compare the vocal timeline as well.
            guard abs(rows[0].start - answer.rows[0].start) < 4,
              abs(rows.last!.start - answer.rows.last!.start) < 8
            else { continue }
          }
          if rows.contains(where: \.exact) || answer == nil {
            answer = Sheet(rows: rows, source: "AMLL")
            break
          }
        }
      } catch { failed = true }
    }
    try Task.checkCancellation()
    if let answer {
      cache.insert((song, answer), at: 0)
      if cache.count > 6 { cache.removeLast() }
    } else if failed {
      throw URLError(.cannotLoadFromNetwork)
    }
    return answer
  }
}
