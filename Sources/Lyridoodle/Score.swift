import AppKit
import CoreText

func unit(_ x: Double) -> Double { min(1, max(0, x)) }
func ease(_ x: Double) -> Double {
  let t = unit(x)
  return t * t * (3 - 2 * t)
}
func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
/// Up and down again. Exactly zero at both ends, so nobody walks on the spot.
func swell(_ x: Double) -> Double { x <= 0 || x >= 1 ? 0 : sin(.pi * x) }

enum Artist {
  case pencil, brush
  var partner: Artist { self == .pencil ? .brush : .pencil }
}

struct Phrase {
  let words: [String]
  let beats: [Double]
  init(_ text: String, _ beats: [Double]) {
    words = text.split(separator: " ").map(String.init)
    precondition(words.count == beats.count && beats.allSatisfy { $0 > 0 })
    self.beats = beats
  }

  /// Every line is handed over the moment it ends, with a breath now and then.
  static func rows(_ phrases: [Phrase], from begin: Double = 0, breath: Double = 0.12) -> [LyricRow] {
    var t = begin
    return phrases.map { phrase in
      let tokens = zip(phrase.words, phrase.beats).enumerated().map { i, pair in
        defer { t += pair.1 }
        return LyricToken(
          text: pair.0 + (i + 1 < phrase.words.count ? " " : ""), start: t, end: t + pair.1)
      }
      t += breath
      return LyricRow(tokens: tokens, exact: true)
    }
  }

  // Our own words for the rehearsal, in seconds.
  static let demo = [
    Phrase(
      "I found a little moon inside my shoe", [0.19, 0.43, 0.16, 0.37, 0.68, 0.44, 0.25, 0.85]),
    Phrase(
      "It left a trail of blue across the hall",
      [0.2, 0.36, 0.17, 0.51, 0.18, 0.61, 0.42, 0.18, 0.68]),
    Phrase("And every time I took another step", [0.27, 0.42, 0.5, 0.23, 0.36, 0.58, 0.68]),
    Phrase(
      "A little bit of sky fell through the floor",
      [0.17, 0.36, 0.33, 0.24, 0.64, 0.38, 0.44, 0.2, 0.96]),
    Phrase("You caught a cloud in your coffee cup", [0.24, 0.4, 0.2, 0.57, 0.19, 0.27, 0.5, 0.58]),
    Phrase(
      "I tucked the thunder underneath the stairs", [0.22, 0.49, 0.19, 0.53, 0.76, 0.22, 0.81]),
    Phrase(
      "We put the stars in envelopes of gold", [0.2, 0.38, 0.21, 0.62, 0.23, 0.74, 0.18, 0.88]),
    Phrase(
      "And sent the night back home in pairs", [0.26, 0.39, 0.2, 0.5, 0.35, 0.57, 0.18, 0.82]),
  ]
}

struct WordBeat {
  let start, end, left, right: Double
}

struct Line {
  let text: String
  let x, width, start, end: Double
  let pass: Int
  let words: [WordBeat]
  let gap: Double
  var exact = true
  var right: Double { x + width }
  var finish: Double { end + gap }
  // Glyphs have fractional advances. A rounded layout width can shift a
  // paw by a whole point at an otherwise seamless change of writer.
  var departure: Double {
    if exact, let last = words.last, last.end > end { return tip(at: end) }
    guard gap == 0, let last = words.last, abs(last.end - end) < 0.0001 else { return right }
    return last.right
  }

  // An instrumental breath inside a timed line leaves the lettering on screen.
  func breath(at t: Double) -> Double {
    guard exact, let next = words.firstIndex(where: { t < $0.end }), next > 0 else { return 0 }
    let after = t - words[next - 1].end
    let before = words[next].start - t
    return ease((after - 0.07) / 0.26) * ease((before - 0.22) / 0.35)
  }

  func tip(at t: Double) -> Double {
    guard let i = words.firstIndex(where: { t < $0.end }) else { return right }
    let w = words[i]
    if i > 0 && t < w.start {
      let previous = words[i - 1]
      let crossing = min(0.28, w.start - previous.end)
      return mix(previous.right, w.left, ease(1 - (w.start - t) / crossing))
    }
    let u = unit((t - w.start) / (w.end - w.start))
    if exact { return mix(w.left, w.right, 0.68 * u + 0.32 * ease(u)) }
    // Estimated words share a velocity at each boundary. The harmonic
    // mean keeps the path monotone even across tiny punctuation tokens.
    func speed(_ index: Int) -> Double {
      guard words.indices.contains(index) else { return 0 }
      let b = words[index]
      return (b.right - b.left) / max(0.001, b.end - b.start)
    }
    let v = speed(i)
    func join(_ other: Double) -> Double {
      guard other * v > 0 else { return 0 }
      return 2 * v * other / (v + other)
    }
    let a = join(speed(i - 1))
    let b = join(speed(i + 1))
    let tangent = u * (1 - u) * ((1 - u) * a - u * b)
    return mix(w.left, w.right, ease(u)) + (w.end - w.start) * tangent
  }
}

/// A word that is sung for a long time. It rises a little with the voice, and
/// comes down with it. Only where the time of the word is known.
struct Held {
  let left, right, start, end: Double
  static let long = 1.0, height = 1.7

  func rise(at t: Double) -> Double {
    let up = ease((t - start - 0.2) / min(1.1, (end - start) * 0.6))
    return up * (1 - ease((t - end) / 0.5)) * ease((end - start - 0.7) / 0.8)
  }
}
extension Line {
  var held: [Held] {
    guard exact else { return [] }
    var found = [Held]()
    var from = 0
    for i in words.indices where i + 1 == words.count || words[i + 1].left - words[i].right > 0.5 {
      defer { from = i + 1 }
      // A word can come in syllables. All of it moves, or it would break.
      let parts = words[from...i]
      guard parts.count < 7, let note = parts.max(by: { $0.end - $0.start < $1.end - $1.start }),
        note.end - note.start >= Held.long
      else { continue }
      found.append(Held(left: parts.first!.left, right: words[i].right, start: note.start, end: note.end))
    }
    return found
  }
}

/// Where the pen is at one moment.
struct Cue {
  let index: Int
  let artist: Artist
  let time, tip: Double
  /// How much of a held note there is in the word being sung.
  let lift: Double
}

/// The whole song, laid out along the Dock. Lines share a row for as long as
/// they fit. A row belongs to one animal, and is called a pass.
struct Score {
  /// An instrumental break. Anything shorter is only a pause, and the words stay.
  static let interval = 9.0
  static let inset = 105.0, margin = 58.0

  let font: NSFont
  let lines: [Line]
  let home: Double
  let passes: [Range<Int>]
  let first: Artist
  let centered: Bool
  /// Room was found for the name of the song on the right.
  let creditFits: Bool

  /// A corner of the first row, kept free while the name of the song is there.
  struct Corner {
    var width: Double
    var until: Double
  }

  /// - Parameters:
  ///   - centered: One line to a row, in the middle. For the preview in Settings.
  ///   - alone: Nobody writes. Every line has the middle of the Dock for itself.
  ///   - turn: A row starts here, with this animal, so better timing can
  ///     take over in the middle of a song without moving anybody.
  init(
    width: Double, sheet: Sheet, style: Style = Style(), centered: Bool = false, alone: Bool = false,
    corner: Corner? = nil, turn: (at: Double, artist: Artist)? = nil
  ) {
    let face = style.font
    font = face
    let centered = centered || alone
    self.centered = centered
    func shape(_ s: String) -> CTLine {
      CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: face]))
    }
    func measure(_ s: String) -> Double {
      ceil(CTLineGetTypographicBounds(shape(s), nil, nil, nil))
    }
    let limit = width - Self.margin
    let sections = Self.split(sheet.rows.map(\.typeset), room: alone ? width - 2 * Self.margin : limit - Self.inset, measure: measure)
    let widths = sections.map { measure($0.text) }
    let home = centered
      ? max(alone ? Self.margin : Self.inset, floor((width - (widths.max() ?? 0)) / 2)) : Self.inset
    self.home = home

    var result = [Line]()
    var pass = 0
    var x = home
    var fits = true
    var turned: Int?
    for (i, row) in sections.enumerated() {
      let text = row.tokens.map(\.text).joined()
      let line = shape(text)
      let w = widths[i]
      let shown = i == 0 ? -Double.infinity : sections[i - 1].start
      func edge(_ shown: Double) -> Double {
        corner.map { shown < $0.until ? limit - $0.width - 24 : limit } ?? limit
      }
      let turning = turn.map { turned == nil && row.start >= $0.at - 0.01 } ?? false
      let rested = i > 0 && row.start - sections[i - 1].end >= Self.interval
      if x > home && (centered || rested || turning || x + w > edge(shown)) {
        pass += 1
        x = home
      }
      if turning { turned = pass }
      if alone { x = floor((width - w) / 2) }
      if x + w > edge(shown) { fits = false }
      let next = i + 1 < sections.count ? sections[i + 1].start : row.end
      let gutter = row.exact ? mix(13, 32, ease((next - row.end) / 0.18)) : 32
      let linked =
        !centered && i + 1 < sections.count && next - row.end < Self.interval
        && x + w + gutter + widths[i + 1] <= edge(row.start)
      // Keep room on the left for the next line before this one is ever
      // shown, by moving this one to the right while there is space.
      if !linked, !alone, x > home, i + 1 < sections.count {
        let clear = home + widths[i + 1] + 16
        if clear + w <= edge(shown) { x = max(x, clear) }
      }
      var offset = 0
      var beats = [WordBeat]()
      for (index, token) in row.tokens.enumerated() {
        let a = CTLineGetOffsetForStringIndex(line, offset, nil)
        offset += token.text.utf16.count
        let b = CTLineGetOffsetForStringIndex(line, offset, nil)
        let until = index + 1 < row.tokens.count ? row.tokens[index + 1].start : max(next, row.end)
        // The space after a word is travel. Counting it as part of the word
        // made short words look finished too early on a held note.
        let spaces = token.text.reversed().prefix(while: { $0.isWhitespace }).count
        let parted = row.exact && spaces > 0 && index + 1 < row.tokens.count
        let stop = parted ? CTLineGetOffsetForStringIndex(line, offset - spaces, nil) : b
        let crossing = parted ? min(0.034, (until - token.start) * 0.07) : 0
        beats.append(
          WordBeat(
            start: token.start, end: max(token.start + 0.001, min(until - crossing, token.end)),
            left: x + min(w, a), right: x + min(w, stop)))
      }
      // Tighten consecutive lines when the singer leaves no time to cross
      // the space between them. Never borrow time from a stamped syllable.
      let joinTime = linked && !row.exact ? min(0.16, (next - row.start) * 0.06) : 0
      let last = i + 1 == sections.count
      let end = last ? row.end : max(row.start + 0.001, min(row.end, next - joinTime))
      // Overlapping singers hand off at the incoming voice. Keep every
      // timestamp of the outgoing singer up to that point.
      if row.end > end && !row.exact {
        let k = (end - row.start) / max(0.001, row.end - row.start)
        beats = beats.map {
          WordBeat(
            start: row.start + ($0.start - row.start) * k,
            end: row.start + ($0.end - row.start) * k, left: $0.left, right: $0.right)
        }
      }
      result.append(
        Line(
          text: text, x: x, width: w, start: row.start, end: end, pass: pass, words: beats,
          gap: last ? 0 : max(0, next - end), exact: row.exact))
      x += w + gutter
    }
    lines = result
    creditFits = fits
    var ranges = [Range<Int>]()
    for (i, line) in result.enumerated() {
      if line.pass == ranges.count {
        ranges.append(i..<(i + 1))
      } else {
        ranges[line.pass] = ranges[line.pass].lowerBound..<(i + 1)
      }
    }
    passes = ranges
    let artist = turn?.artist ?? .pencil
    first = (turned ?? 0).isMultiple(of: 2) ? artist : artist.partner
  }

  /// Only a line longer than the whole Dock is split, and at a natural place.
  private static func split(_ rows: [LyricRow], room: Double, measure: (String) -> Double)
    -> [LyricRow]
  {
    var sections = [LyricRow]()
    for (index, row) in rows.enumerated() where !row.tokens.isEmpty {
      let next = rows.dropFirst(index + 1).first(where: { !$0.tokens.isEmpty })?.start ?? .infinity
      let first = sections.count
      if measure(row.text) <= room {
        sections.append(row)
        continue
      }
      var tokens = [LyricToken]()
      for word in row.tokens {
        if measure(word.text) <= room {
          tokens.append(word)
          continue
        }
        // One word wider than the Dock. Nothing natural is left to do.
        let span = (word.end - word.start) / Double(max(1, word.text.count))
        for (i, c) in word.text.enumerated() {
          tokens.append(
            LyricToken(
              text: String(c), start: word.start + span * Double(i),
              end: word.start + span * Double(i + 1)))
        }
      }
      var i = 0
      while i < tokens.count {
        var j = i + 1
        var phrase = tokens[i].text
        var clause: Int?
        while j < tokens.count {
          if let last = phrase.trimmingCharacters(in: .whitespaces).last,
            ",;:!?，。！？、".contains(last)
          {
            clause = j
          }
          let trial = phrase + tokens[j].text
          if measure(trial.trimmingCharacters(in: .whitespaces)) > room { break }
          phrase = trial
          j += 1
        }
        if j < tokens.count {
          // Favor a clause, otherwise a word. A syllable inside a word is a
          // poor place to pass the brush.
          func ends(_ k: Int) -> Bool { tokens[k - 1].text.last?.isWhitespace == true }
          if let clause, clause > i + 1 {
            j = clause
          } else if let boundary = (i + 1...j).last(where: ends) {
            j = boundary
            if j == tokens.count - 1, j > i + 2, let earlier = (i + 1..<j).last(where: ends) {
              j = earlier
            }
          }
        }
        // Avoid a dangling syllable or a fragment that starts after the next voice.
        if j < tokens.count, tokens[j].start >= min(next, row.end) - 0.15 {
          while j > i + 1 {
            let tail = tokens[(j - 1)...].map(\.text).joined().trimmingCharacters(in: .whitespaces)
            guard measure(tail) <= room else { break }
            j -= 1
            if tokens[j].start < min(next, row.end) - 0.15 { break }
          }
        }
        sections.append(LyricRow(tokens: Array(tokens[i..<j]), exact: row.exact))
        i = j
      }
      // A long overlapping duet may have several entire fragments after the
      // incoming voice. Keep the incoming timestamp and fit only that tail.
      if sections.count > first + 1, let last = sections.last, last.start >= next, next > row.start {
        var from = sections.count - 1
        while from > first && sections[from].start >= next { from -= 1 }
        let anchor = sections[from].start
        let ratio = (next - anchor) / max(0.001, row.end - anchor)
        for k in from..<sections.count {
          sections[k].tokens = sections[k].tokens.map {
            LyricToken(text: $0.text, start: anchor + ($0.start - anchor) * ratio,
                       end: anchor + ($0.end - anchor) * ratio)
          }
        }
      }
    }
    return sections
  }

  /// When a line has the Dock to itself, if nobody writes.
  func solo(_ i: Int) -> (enter: Double, rise: Double, leave: Double) {
    func enter(_ i: Int) -> Double {
      guard i > 0 else { return lines[0].start - 1 }
      let gap = lines[i].start - lines[i - 1].end
      return lines[i].start - min(1, max(0.1, gap * 0.45))
    }
    let from = enter(i)
    let next = i + 1 < lines.count ? enter(i + 1) : .infinity
    let end = lines[i].end
    let wait = next - end
    let leave = wait.isFinite ? next - max(0, wait - 1.6) * ease((wait - 5) / 3) : end + 1.6
    return (from, min(0.3, max(0.14, (lines[i].start - from) * 0.9)), leave)
  }

  func artist(_ pass: Int) -> Artist { pass.isMultiple(of: 2) ? first : first.partner }
  /// The last line that has started. Exact duets can overlap, so look for
  /// entrances and never for endings.
  func index(at t: Double) -> Int {
    var lo = 0
    var hi = lines.count
    while lo < hi {
      let middle = (lo + hi) / 2
      if lines[middle].start <= t { lo = middle + 1 } else { hi = middle }
    }
    return max(0, lo - 1)
  }

  func cue(at t: Double) -> Cue {
    let i = index(at: t)
    let line = lines[i]
    var tip = line.tip(at: t)
    if i + 1 < lines.count, lines[i + 1].pass == line.pass, t >= line.end {
      let next = lines[i + 1]
      let crossing = max(0.001, min(0.45, line.gap))
      tip = mix(line.right, next.x, ease((t - next.start + crossing) / crossing))
    }
    let word = line.exact ? line.words.first { t < $0.end } : nil
    let lift =
      word.map { w in
        sin(Double.pi * unit((t - w.start) / (w.end - w.start)))
          * unit((w.end - w.start - 0.46) / 0.42)
      } ?? 0
    return Cue(index: i, artist: artist(line.pass), time: t, tip: tip, lift: lift)
  }
}
