import AppKit
import CoreText

func unit(_ x: Double) -> Double { min(1, max(0, x)) }
func ease(_ x: Double) -> Double {
  let t = unit(x)
  return t * t * (3 - 2 * t)
}
func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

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

  // Original rehearsal, in seconds. All the timings belong to this silent loop.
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

struct Cue {
  let index: Int
  let artist: Artist
  let time, tip, passAge, passStart, passEnd: Double
  let oldIndex: Int?
  let wraps: Bool
  let lift: Double
}

struct Score {
  var live = false
  let font: NSFont
  let lines: [Line]
  let duration: Double
  private let ranges: [Range<Int>]
  var passes: Int { ranges.count }
  private static func passRanges(_ lines: [Line]) -> [Range<Int>] {
    var ranges = [Range<Int>]()
    var begin = 0
    for i in lines.indices where i == lines.count - 1 || lines[i].pass != lines[i + 1].pass {
      ranges.append(begin..<(i + 1))
      begin = i + 1
    }
    return ranges
  }
  let home: Double
  static let inset = 105.0
  static let margin = 58.0

  init(
    width: Double, phrases: [Phrase] = Phrase.demo, style: Style = Style(), centered: Bool = false
  ) {
    let face = style.font
    font = face
    let room = width - Self.inset - Self.margin
    precondition(room > 0)
    func shape(_ s: String) -> CTLine {
      CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: face]))
    }
    func measure(_ s: String) -> Double {
      ceil(CTLineGetTypographicBounds(shape(s), nil, nil, nil))
    }
    var pieces: [(String, [Double])] = []
    for phrase in phrases {
      var i = 0
      while i < phrase.words.count {
        var j = phrase.words.count
        func text(_ j: Int) -> String { phrase.words[i..<j].joined(separator: " ") }
        while j > i + 1 && measure(text(j)) > room { j -= 1 }
        if j < phrase.words.count {
          // Prefer a clause ending, and avoid a one-word last row.
          if let k = (i + 1...j).last(where: {
            phrase.words[$0 - 1].last.map { ",.!?".contains($0) } == true
          }) {
            j = k
          } else if j == phrase.words.count - 1 && j > i + 1 {
            j -= 1
          }
        }
        pieces.append((text(j), Array(phrase.beats[i..<j])))
        i = j
      }
    }
    let widest = centered ? pieces.map { measure($0.0) }.max() ?? 0 : 0
    home = centered ? max(Self.inset, floor((width - widest) / 2)) : Self.inset
    var x = home
    var pass = 0
    var t = 0.0
    var result = [Line]()
    let gap = 32.0
    for (i, piece) in pieces.enumerated() {
      let (text, beats) = piece
      let line = shape(text)
      let w = measure(text)
      if x > home && (centered || x + w > width - Self.margin) {
        x = home
        pass += 1
      }
      let start = t
      var offset = 0
      var words = [WordBeat]()
      for (word, span) in zip(text.split(separator: " "), beats) {
        let a = CTLineGetOffsetForStringIndex(line, offset, nil)
        offset += word.utf16.count
        let b = CTLineGetOffsetForStringIndex(line, offset, nil)
        // A tiny breath between words lets the tip cross the space continuously.
        let breath = offset == text.utf16.count ? 0 : min(0.044, span * 0.16)
        words.append(WordBeat(start: t, end: t + span - breath, left: x + a, right: x + b))
        offset += 1
        t += span
      }
      let wraps =
        centered || i + 1 == pieces.count
        || x + w + gap + measure(pieces[i + 1].0) > width - Self.margin
      let pause = wraps ? 0.0 : 0.23
      result.append(
        Line(text: text, x: x, width: w, start: start, end: t, pass: pass, words: words, gap: pause)
      )
      t += pause
      x += w + gap
    }
    lines = result
    duration = t
    ranges = Self.passRanges(result)
  }

  init(width: Double, sheet: Sheet, style: Style = Style()) {
    live = true
    font = style.font
    home = Self.inset
    let room = width - Self.margin - Self.inset
    let face = style.font
    func shape(_ s: String) -> CTLine {
      CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: face]))
    }
    func measure(_ s: String) -> Double {
      ceil(CTLineGetTypographicBounds(shape(s), nil, nil, nil))
    }
    var sections = [LyricRow]()
    for row in sheet.rows where !row.tokens.isEmpty {
      var tokens = [LyricToken]()
      for word in row.tokens {
        if measure(word.text) <= room {
          tokens.append(word)
          continue
        }
        // Only a single token wider than the whole Dock needs grapheme cuts.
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
          // Favor a clause, otherwise a word. A TTML syllable span
          // inside a word is a poor place to pass the brush.
          if let clause, clause > i + 1 {
            j = clause
          } else if let boundary = (i + 1...j).last(where: {
            tokens[$0 - 1].text.last?.isWhitespace == true
          }) {
            j = boundary
            if j == tokens.count - 1, j > i + 2,
              let earlier = (i + 1..<j).last(where: {
                tokens[$0 - 1].text.last?.isWhitespace == true
              })
            {
              j = earlier
            }
          }
        }
        sections.append(LyricRow(tokens: Array(tokens[i..<j]), exact: row.exact))
        i = j
      }
    }
    let widths = sections.map { measure($0.text) }
    var result = [Line]()
    var pass = 0
    var x = Self.inset
    for (i, row) in sections.enumerated() {
      let text = row.tokens.map(\.text).joined()
      let line = shape(text)
      let w = widths[i]
      if x > Self.inset && x + w > width - Self.margin {
        pass += 1
        x = Self.inset
      }
      let next = i + 1 < sections.count ? sections[i + 1].start : row.end
      let gutter = row.exact ? mix(13, 32, ease((next - row.end) / 0.18)) : 32
      let linked = i+1 < sections.count && x+w+gutter+widths[i+1] <= width-Self.margin
      // Reserve the next left entrance before this line is ever displayed.
      // Use unused room to its right, keeping both lines whole and stationary.
      if !linked, x > home, i+1 < sections.count {
        let clear = home + widths[i+1] + 16
        if clear+w <= width-Self.margin {x = max(x,clear)}
      }
      var offset = 0
      var beats = [WordBeat]()
      for (index, token) in row.tokens.enumerated() {
        let a = CTLineGetOffsetForStringIndex(line, offset, nil)
        offset += token.text.utf16.count
        let b = CTLineGetOffsetForStringIndex(line, offset, nil)
        let until = index + 1 < row.tokens.count ? row.tokens[index + 1].start : next
        // Attached spaces are travel between syllables. Counting them as
        // sung width made a short word look finished too early on a hold.
        let spaces = token.text.reversed().prefix(while: { $0.isWhitespace }).count
        let split = row.exact && spaces > 0 && index + 1 < row.tokens.count
        let stop = split ? CTLineGetOffsetForStringIndex(line, offset - spaces, nil) : b
        let crossing = split ? min(0.034, (until - token.start) * 0.07) : 0
        beats.append(
          WordBeat(
            start: token.start, end: max(token.start + 0.001, min(until - crossing, token.end)),
            left: x + min(w, a),
            right: x + min(w, stop)))
      }
      // Tighten consecutive lines when the singer leaves no time to
      // cross the gutter. Never borrow time from a stamped syllable.
      let joinTime = linked && !row.exact ? min(0.16, (next - row.start) * 0.06) : 0
      let end = max(row.start, min(row.end, next - joinTime))
      if joinTime > 0 && row.end > end {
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
          gap: max(0, next - end), exact: row.exact))
      x += w + gutter
    }
    lines = result
    ranges = Self.passRanges(result)
    duration = result.last?.end ?? 0
  }

  func cue(at seconds: Double) -> Cue {
    let loop = live ? 0 : Int(seconds / duration)
    let t = live ? seconds : seconds.truncatingRemainder(dividingBy: duration)
    // Binary search vocal entrances. Exact TTML duets can overlap and
    // floating-point addition of end + gap can lose a frame at the join.
    var lo = 0
    var hi = lines.count
    while lo < hi {
      let middle = (lo + hi) / 2
      if lines[middle].start <= t { lo = middle + 1 } else { hi = middle }
    }
    let i = max(0, lo - 1)
    let line = lines[i]
    let next = lines[(i + 1) % lines.count]
    let indices = ranges[line.pass]
    let start = indices.lowerBound
    let last = lines[indices.upperBound - 1]
    let wraps = i + 1 == lines.count || next.pass != line.pass
    let crossing = max(0.001, min(0.45, line.gap))
    let tip =
      t < line.end || wraps
      ? line.tip(at: t) : mix(line.right, next.x, ease((t - next.start + crossing) / crossing))
    let old = start == 0 ? (loop == 0 ? nil : lines.count - 1) : start - 1
    let word = line.words.first { t < $0.end }
    let lift =
      !line.exact
      ? 0
      : word.map { w in
        sin(Double.pi * unit((t - w.start) / (w.end - w.start)))
          * unit((w.end - w.start - 0.46) / 0.42)
      } ?? 0
    return Cue(
      index: i, artist: (loop * passes + line.pass).isMultiple(of: 2) ? .pencil : .brush,
      time: t, tip: tip, passAge: max(0, t - lines[start].start), passStart: lines[start].start,
      passEnd: last.end, oldIndex: old, wraps: wraps, lift: lift)
  }
}
