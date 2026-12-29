import Foundation

struct Recording: Sendable, Equatable {
  var title: String
  var artist: String
  var duration: Double
  var genre = ""
  static func normalized(_ value: String) -> String {
    value.folding(
      options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive],
      locale: Locale(identifier: "en_US_POSIX")
    )
    .components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
  }
  static func base(_ name: String) -> String {
    // Keep version words like "live", "remix", "acoustic" and "edit".
    name.replacingOccurrences(
      of: #"(?i)\s*[(\[]?(?:feat\.|featuring|ft\.)\s+[^)\]]+[)\]]?"#, with: "",
      options: .regularExpression
    )
    .trimmingCharacters(in: .whitespaces)
  }
  static func credits(_ artist: String) -> [String] {
    let clean = base(artist).replacingOccurrences(of: " & ", with: ", ").replacingOccurrences(
      of: "、", with: ", ")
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
    let simple = Recording(title: plain, artist: main, duration: duration)
    if simple != queries.first && !plain.isEmpty && !main.isEmpty { queries.append(simple) }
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
    return ours.first == theirs.first && !ours.isEmpty
  }
  var paletteIndex: Int {
    (title + artist).utf8.reduce(0) { ($0 * 31 + Int($1)) % 997 } % Style.colors.count
  }
}

struct LyricToken: Sendable {
  var text: String
  var start: Double
  var end: Double
}
struct LyricRow: Sendable {
  var tokens: [LyricToken]
  var exact: Bool
  var start: Double { tokens.first!.start }
  var end: Double { tokens.last!.end }
  var text: String { tokens.map(\.text).joined().trimmingCharacters(in: .whitespaces) }
}
struct Sheet: Sendable {
  let rows: [LyricRow]
  let source: String
  var detailed: Bool { rows.contains(where: { $0.exact }) }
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

  static func lrc(_ data: String, duration: Double) -> [LyricRow] {
    let tags = try! NSRegularExpression(pattern: #"\[(\d{1,3}:\d{1,2}(?:\.\d+)?)\]"#)
    let word = try! NSRegularExpression(pattern: #"<(\d{1,3}:\d{1,2}(?:\.\d+)?)>"#)
    var offset = 0.0
    var entries = [(Double, String)]()
    for raw in data.split(whereSeparator: \.isNewline) {
      let line = String(raw).trimmingCharacters(in: .whitespaces)
      if line.lowercased().hasPrefix("[offset:") {
        offset = (Double(line.dropFirst(8).dropLast()) ?? 0) / 1000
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
    var rows = [LyricRow]()
    for (i, line) in entries.enumerated() {
      let start = max(0, line.0 - offset)
      let next = i + 1 < entries.count ? min(duration, entries[i + 1].0 - offset) : duration
      guard !line.1.isEmpty, next > start + 0.05, line.1.count < 1200 else { continue }
      let text = line.1 as NSString
      let marks = word.matches(in: line.1, range: NSRange(location: 0, length: text.length))
      var tokens = [LyricToken]()
      let limit = min(next, start + max(2.4, min(10, Double(line.1.count) * 0.165)))
      for (j, mark) in marks.enumerated() {
        let end = j + 1 < marks.count ? marks[j + 1].range.location : text.length
        let str = text.substring(
          with: NSRange(location: NSMaxRange(mark.range), length: end - NSMaxRange(mark.range)))
        guard let t = stamp(text.substring(with: mark.range(at: 1))), !str.isEmpty else { continue }
        let stop =
          j + 1 < marks.count
          ? stamp(text.substring(with: marks[j + 1].range(at: 1))).map { $0 - offset } ?? next
          : min(next, max(limit, t - offset + 0.3))
        if t - offset >= start - 0.1 && stop > t - offset && t - offset < next {
          tokens.append(LyricToken(text: str, start: max(0, t - offset), end: min(next, stop)))
        }
      }
      let plain = word.stringByReplacingMatches(
        in: line.1, range: NSRange(location: 0, length: text.length), withTemplate: "")
      let exact = !tokens.isEmpty && tokens.map(\.text).joined() == plain
      if !exact { tokens = estimate(plain, from: start, to: limit) }
      if !tokens.isEmpty { rows.append(LyricRow(tokens: tokens, exact: exact)) }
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
    let role = a["ttm:role"] ?? a["role"] ?? ""
    if skipped > 0 || ["x-bg", "x-translation", "x-roman", "x-romanization"].contains(role) {
      skipped += 1
      return
    }
    guard let t = Timings.stamp(a["begin"]), let end = Timings.stamp(a["end"]), end > t else {
      return
    }
    if elementName == "p" {
      paragraph = (t, end)
      text = ""
      tokens = []
      run = nil
    } else if elementName == "span", paragraph != nil {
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
    if elementName == "span", let (start, end) = run {
      if !fragment.isEmpty { tokens.append(LyricToken(text: fragment, start: start, end: end)) }
      run = nil
    } else if elementName == "p", let (start, end) = paragraph {
      defer { paragraph = nil }
      let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !clean.isEmpty, clean.count < 1200 else { return }
      let exact =
        !tokens.isEmpty
        && Recording.normalized(tokens.map(\.text).joined()) == Recording.normalized(clean)
        && zip(tokens, tokens.dropFirst()).allSatisfy { $0.start < $1.start }
      if !exact { tokens = Timings.estimate(clean, from: start, to: end) }
      if !tokens.isEmpty { rows.append(LyricRow(tokens: tokens, exact: exact)) }
    }
  }
}
