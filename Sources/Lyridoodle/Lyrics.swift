import Foundation

struct Recording: Sendable, Equatable {
  var title: String
  var artist: String
  var duration: Double
  var genre = ""
  var album = ""
  var spotifyID = ""
  static func normalized(_ value: String) -> String {
    value.folding(
      options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive],
      locale: Locale(identifier: "en_US_POSIX")
    )
    .components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
  }
  static func base(_ name: String) -> String {
    // A retail reissue can share the original timing. Preserve performance
    // identifiers (live, cover, edit, remix) even after a featured credit.
    guard
      name.contains("(") || name.contains("[") || name.contains("-") || name.contains("–")
        || name.localizedCaseInsensitiveContains(" f")
    else {
      return name.trimmingCharacters(in: .whitespaces)
    }
    return name.replacingOccurrences(
      of: #"(?i)\s*[(\[]?\b(?:feat\.?|featuring|ft\.?)\s+[^)\]]+?[)\]](?=\s|$)"#, with: "",
      options: .regularExpression
    )
    .replacingOccurrences(
      of: #"(?i)\s+\b(?:feat\.?|featuring|ft\.?)\s+.+?(?=\s+[-–]\s+|$)"#, with: "",
      options: .regularExpression
    )
    .replacingOccurrences(
      of:
        #"(?i)\s*(?:[-–]\s*|[(\[])(?:\d{4}\s+)?(?:digital(?:ly)?\s+)?remaster(?:ed)?(?:\s+\d{4})?[)\]]?\s*$"#,
      with: "", options: .regularExpression
    )
    .trimmingCharacters(in: .whitespaces)
  }
  static func credits(_ artist: String) -> [String] {
    let clean = base(artist).replacingOccurrences(
      of: #"(?i)\s+(?:&|×|x|with|vs\.?)\s+|[、，]|,\s+"#, with: ", ", options: .regularExpression)
    return clean.components(separatedBy: ", ").map {
      $0.trimmingCharacters(in: .whitespacesAndNewlines)
    }.filter { !$0.isEmpty }
  }
  var queries: [Recording] {
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let performer = artist.trimmingCharacters(in: .whitespacesAndNewlines)
    var queries = [Recording(title: name, artist: performer, duration: duration)]
    let main = Self.credits(performer).first ?? performer
    let plain = Self.base(name).replacingOccurrences(of: "’", with: "'")
    func add(_ title: String, _ artist: String) {
      let q = Recording(title: title, artist: artist, duration: duration)
      if !title.isEmpty && !artist.isEmpty && !queries.contains(q) { queries.append(q) }
    }
    if performer != main { add(plain, performer) }
    add(plain, main)
    return queries
  }
  func matches(_ name: String, _ performer: String) -> Bool {
    guard Self.normalized(Self.base(title)) == Self.normalized(Self.base(name)) else {
      return false
    }
    let a = Self.normalized(Self.base(artist))
    let b = Self.normalized(Self.base(performer))
    guard !a.isEmpty && !b.isEmpty else { return false }
    if a == b { return true }
    let ours = Self.credits(artist).map(Self.normalized)
    let theirs = Self.credits(performer).map(Self.normalized)
    guard let first = ours.first, !first.isEmpty else { return false }
    if ours.count > 1 && theirs.count > 1 { return Set(ours) == Set(theirs) }
    return first == theirs.first
  }
  /// Everybody but the main artist, from the title and from the credit.
  static func guests(_ name: String, _ performer: String) -> Set<String> {
    var found = Set(credits(performer).dropFirst().map(normalized))
    for text in [name, performer] {
      guard
        let mention = text.range(
          of: #"(?i)\b(?:feat\.?|featuring|ft\.?)\s+[^)\]]+?(?=\s+[-–]\s+|[)\]]|$)"#, options: .regularExpression)
      else { continue }
      let names = text[mention].replacingOccurrences(
        of: #"(?i)^(?:feat\.?|featuring|ft\.?)\s+"#, with: "", options: .regularExpression)
      found.formUnion(credits(names.replacingOccurrences(of: " and ", with: ", ")).map(normalized))
    }
    let main = credits(performer).first.map(normalized)
    return found.filter { !$0.isEmpty && $0 != main }
  }
  /// A version with a guest can have the title and the length of the one
  /// without, and other words. Validate credits before comparing timing.
  func sameVersion(_ name: String, _ performer: String) -> Bool {
    matches(name, performer) && Self.guests(title, artist) == Self.guests(name, performer)
  }

  // The fuzzy backup returns timing, without the recording credits needed to
  // distinguish a featured performance from the original.
  var needsVersionCheck: Bool {
    !Self.guests(title, "").isEmpty || !Self.guests(artist, "").isEmpty
      || title.range(of: #"(?i)(?:[(\[]|\s[-–]\s).*\b(live|remix|cover|demo|edit|acoustic|instrumental|karaoke)\b"#,
                     options: .regularExpression) != nil
  }
  /// The title for the opening. A guest who is in the credit already isn't
  /// named again.
  var headline: String {
    let short = title.replacingOccurrences(
      of: #"(?i)\s*[(\[]?\b(?:feat\.?|featuring|ft\.?)\s+[^)\]]+[)\]]?"#, with: "", options: .regularExpression)
    let named = Self.guests("", artist)
    return !short.isEmpty && Self.guests(title, "").isSubset(of: named) ? short : title
  }
  var paletteIndex: Int {
    (title + artist).utf8.reduce(0) { ($0 * 31 + Int($1)) % 997 } % Style.colors.count
  }
}

struct LyricToken: Codable, Sendable {
  var text: String
  var start: Double
  var end: Double
}
struct LyricRow: Codable, Sendable {
  var tokens: [LyricToken]
  var exact: Bool
  var estimatedEnd = false
  var start: Double { tokens.first!.start }
  var end: Double { tokens.last!.end }
  var text: String { tokens.map(\.text).joined().trimmingCharacters(in: .whitespaces) }
}
extension LyricRow {
  /// Ready to be drawn.
  var typeset: LyricRow {
    var row = self
    for i in row.tokens.indices { row.tokens[i].text = row.tokens[i].text.typeset }
    return row
  }
}
extension String {
  /// Lyrics are typed with straight apostrophes. In large letters they look like a mistake.
  var typeset: String { replacingOccurrences(of: "'", with: "’") }
}
struct Sheet: Codable, Sendable {
  let rows: [LyricRow]
  let source: String
  var detailed: Bool { rows.contains(where: { $0.exact }) }
  /// Nothing about it is a guess.
  var complete: Bool { rows.allSatisfy { $0.exact && !$0.estimatedEnd } }
  var timingDescription: String {
    if !detailed { return "Line timing" }
    if rows.allSatisfy(\.exact) {
      return "Word timing"
    }
    return "Word and line timing"
  }
  func improves(_ current: Sheet) -> Bool {
    guard let first = rows.first, let last = rows.last,
      let original = current.rows.first, let final = current.rows.last,
      abs(first.start - original.start) < 4, abs(last.start - final.start) < 8
    else { return false }
    func coverage(_ sheet: Sheet) -> Double {
      sheet.rows.reduce(0.0) { sum, row in
        sum + (row.exact ? min(12, row.end - row.start) * (row.estimatedEnd ? 0.85 : 1) : 0)
      }
    }
    return rows.count * 2 >= current.rows.count && coverage(self) > coverage(current) + 0.01
  }
}

enum Timings {
  static func stamp(_ value: String?) -> Double? {
    guard var s = value else { return nil }
    let ms = s.hasSuffix("ms")
    if ms { s.removeLast(2) } else if s.hasSuffix("s") { s.removeLast() }
    let parts = s.split(separator: ":")
    guard !parts.isEmpty, parts.count <= 3 else { return nil }
    var seconds = 0.0
    for part in parts {
      guard let v = Double(part), v >= 0, v.isFinite else { return nil }
      seconds = 60 * seconds + v
      guard seconds.isFinite else { return nil }
    }
    return seconds / (ms ? 1000 : 1)
  }

  // Distribute a line across words, preserving punctuation and unspaced scripts.
  static func estimate(_ text: String, from: Double, to: Double) -> [LyricToken] {
    var pieces = [String]()
    var previousSpace = true
    for c in text {
      let separate =
        c.unicodeScalars.first.map {
          (0x3040...0x9fff).contains($0.value) || (0xac00...0xd7af).contains($0.value)
        } ?? false
      if !c.isWhitespace && (previousSpace || separate || pieces.isEmpty) { pieces.append("") }
      if pieces.isEmpty { continue }
      pieces[pieces.count - 1].append(c)
      previousSpace = c.isWhitespace
    }
    let weights = pieces.map { sqrt(Double($0.trimmingCharacters(in: .whitespaces).count) + 1) }
    let total = weights.reduce(0, +)
    var cursor = from
    return zip(pieces, weights).map { piece, weight in
      let start = cursor
      cursor += (to - from) * weight / total
      return LyricToken(text: piece, start: start, end: cursor)
    }
  }

  /// Written signs differ in length. One of these takes as long as a syllable.
  private static func size(_ text: String) -> Double {
    text.unicodeScalars.reduce(0) { sum, c in
      sum + ((0x3040...0x9fff).contains(c.value) || (0xac00...0xd7af).contains(c.value) ? 2.6 : 1)
    }
  }
  /// Seconds for each letter, from the lines that follow each other directly.
  /// A ballad takes three times as long over a word as a rap.
  static func pace(_ entries: [(Double, String)], duration: Double) -> Double {
    var each = [Double]()
    for (i, line) in entries.enumerated() where i + 1 < entries.count {
      let plain = line.1.replacingOccurrences(
        of: #"<[^>]*>"#, with: "", options: .regularExpression)
      let span = entries[i + 1].0 - line.0
      if plain.count > 3, span > 0.3, span < 20 { each.append(span / (size(plain) + 2)) }
    }
    guard each.count >= 4 else { return 0.165 }
    each.sort()
    // Pauses only ever add time, so look below the middle.
    return min(0.42, max(0.045, each[each.count * 2 / 5] * 1.08))
  }

  static func hasWordDetail(_ tokens: [LyricToken]) -> Bool {
    guard let first = tokens.first else { return false }
    // A single span containing a whole phrase supplies only a line time.
    if tokens.count > 1 { return true }
    // A single unspaced CJK phrase can contain many words.
    return estimate(first.text, from: first.start, to: first.end).count == 1
  }

  /// Lines written by many hands. A second line with the same time is a
  /// translation. A blank right after a line would leave no time to sing it.
  private static func tidy(_ entries: [(Double, String)]) -> [(Double, String)] {
    var kept = [(Double, String)]()
    for entry in entries {
      if let last = kept.last, !last.1.isEmpty, entry.0 - last.0 < 0.3 {
        if entry.1.isEmpty || entry.0 - last.0 < 0.05 { continue }
        if !last.1.contains("<"), !entry.1.contains("<") {
          kept[kept.count - 1].1 += " " + entry.1
          continue
        }
      }
      kept.append(entry)
    }
    return kept
  }

  static func lrc(_ data: String, duration: Double) -> [LyricRow] {
    let tags = try! NSRegularExpression(pattern: #"\[(\d{1,3}:\d{1,2}(?:\.\d+)?)\]"#)
    let word = try! NSRegularExpression(pattern: #"<(\d{1,3}:\d{1,2}(?:\.\d+)?)>"#)
    var offset = 0.0
    var entries = [(Double, String)]()
    for raw in data.split(whereSeparator: \.isNewline) {
      let line = String(raw).trimmingCharacters(in: .whitespaces)
      if line.lowercased().hasPrefix("[offset:") {
        if let ms = Double(line.dropFirst(8).dropLast()), ms.isFinite { offset = ms / 1000 }
      }
      let matches = tags.matches(in: line, range: NSRange(location: 0, length: line.utf16.count))
      guard let last = matches.last else { continue }
      let content = (line as NSString).substring(from: NSMaxRange(last.range)).trimmingCharacters(
        in: .whitespaces)
      for m in matches {
        if let t = stamp((line as NSString).substring(with: m.range(at: 1))) {
          entries.append((t, content))
        }
      }
    }
    entries.sort { $0.0 < $1.0 }
    entries = tidy(entries)
    let pace = pace(entries, duration: duration)
    var rows = [LyricRow]()
    for (i, line) in entries.enumerated() {
      let start = max(0, line.0 - offset)
      let next = i + 1 < entries.count ? min(duration, entries[i + 1].0 - offset) : duration
      guard !line.1.isEmpty, next > start + 0.05, line.1.count < 1200 else { continue }
      let text = line.1 as NSString
      let marks = word.matches(in: line.1, range: NSRange(location: 0, length: text.length))
      var tokens = [LyricToken]()
      let plain = word.stringByReplacingMatches(
        in: line.1, range: NSRange(location: 0, length: text.length), withTemplate: "")
      // Include the first word when an enhanced LRC uses the line timestamp
      // in place of its first inline mark.
      if let first = marks.first, first.range.location > 0,
        let firstTime = stamp(text.substring(with: first.range(at: 1))), firstTime - offset > start
      {
        let pre = text.substring(to: first.range.location)
        if !pre.trimmingCharacters(in: .whitespaces).isEmpty {
          tokens.append(LyricToken(text: pre, start: start, end: min(next, firstTime - offset)))
        }
      }
      // Sing until the next line, at the pace of this song. A pause between
      // two verses should not stretch a short line across it.
      let typical = max(1.6, min(12, (size(plain) + 2) * pace))
      let limit = next - start <= typical * 1.5 ? next : start + typical
      var inferred = false
      for (j, mark) in marks.enumerated() {
        let end = j + 1 < marks.count ? marks[j + 1].range.location : text.length
        let str = text.substring(
          with: NSRange(location: NSMaxRange(mark.range), length: end - NSMaxRange(mark.range)))
        guard let t = stamp(text.substring(with: mark.range(at: 1))), !str.isEmpty else { continue }
        let stop =
          j + 1 < marks.count
          ? stamp(text.substring(with: marks[j + 1].range(at: 1))).map { $0 - offset } ?? next
          : min(next, max(limit, t - offset + 0.3))
        if j + 1 == marks.count { inferred = true }
        if t - offset >= start - 0.1 && stop > t - offset && t - offset < next {
          tokens.append(LyricToken(text: str, start: max(0, t - offset), end: min(next, stop)))
        }
      }
      let exact =
        !plain.trimmingCharacters(in: .whitespaces).isEmpty && hasWordDetail(tokens)
        && tokens.map(\.text).joined() == plain
        && zip(tokens, tokens.dropFirst()).allSatisfy { $0.start < $1.start }
      if !exact { tokens = estimate(plain, from: start, to: limit) }
      if !tokens.isEmpty {
        rows.append(LyricRow(tokens: tokens, exact: exact, estimatedEnd: inferred && exact))
      }
    }
    return rows
  }
}

// Ignore backing vocals, translations and romanizations. Only the primary
// vocal line owns the writing point.
final class TTML: NSObject, XMLParserDelegate {
  private var rows = [LyricRow]()
  private var tokens = [LyricToken]()
  private var paragraph: (Double, Double)?
  private var run: (Double, Double)?
  private var skipped = 0
  private var containedSpans = 0
  private var text = "", fragment = ""
  static func read(_ data: Data, duration: Double) -> [LyricRow] {
    let parser = XMLParser(data: data)
    parser.shouldResolveExternalEntities = false
    let delegate = TTML()
    parser.delegate = delegate
    guard parser.parse() else { return [] }
    let lines = delegate.rows.sorted { $0.start < $1.start }
    guard let last = lines.last, last.end <= duration + 1.5,
      duration - last.end < max(38, duration * 0.24)
    else { return [] }
    return lines
  }
  func parser(
    _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
    qualifiedName: String?, attributes a: [String: String]
  ) {
    let name = elementName.split(separator: ":").last
    let role = a["ttm:role"] ?? a["role"] ?? ""
    if skipped > 0 || ["x-bg", "x-translation", "x-roman", "x-romanization"].contains(role) {
      skipped += 1
      return
    }
    if name == "span", run != nil {
      containedSpans += 1
      return
    }
    guard let t = Timings.stamp(a["begin"]),
      let end = Timings.stamp(a["end"]) ?? Timings.stamp(a["dur"]).map({ t + $0 }), end > t
    else {
      return
    }
    if name == "p" {
      paragraph = (t, end)
      text = ""
      tokens = []
      run = nil
    } else if name == "span", paragraph != nil {
      run = (t, end)
      fragment = ""
    }
  }
  func parser(_ parser: XMLParser, foundCharacters string: String) {
    guard skipped == 0, paragraph != nil else { return }
    text += string
    if run != nil {
      fragment += string
    } else if !tokens.isEmpty && !string.isEmpty && string.allSatisfy(\.isWhitespace) {
      tokens[tokens.count - 1].text = "\(tokens.last!.text.trimmingCharacters(in:.whitespaces)) "
    }
  }
  func parser(
    _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
    qualifiedName: String?
  ) {
    if skipped > 0 {
      skipped -= 1
      return
    }
    let name = elementName.split(separator: ":").last
    if name == "span", containedSpans > 0 {
      containedSpans -= 1
      return
    }
    if name == "span", let (start, end) = run {
      let value = fragment.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      let trimmed =
        (tokens.isEmpty || tokens.last?.text.last == " ") && value.hasPrefix(" ")
        ? String(value.dropFirst()) : value
      if !trimmed.isEmpty { tokens.append(LyricToken(text: trimmed, start: start, end: end)) }
      run = nil
    } else if name == "p", let (start, end) = paragraph {
      defer { paragraph = nil }
      let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      guard !clean.isEmpty, clean.count < 1200 else { return }
      let exact =
        Timings.hasWordDetail(tokens)
        && tokens.map(\.text).joined().trimmingCharacters(in: .whitespaces) == clean
        && tokens.first!.start >= start - 0.12 && tokens.last!.end <= end + 0.12
        && zip(tokens, tokens.dropFirst()).allSatisfy { $0.start < $1.start }
      if !exact { tokens = Timings.estimate(clean, from: start, to: end) }
      if !tokens.isEmpty { rows.append(LyricRow(tokens: tokens, exact: exact)) }
    }
  }
}
