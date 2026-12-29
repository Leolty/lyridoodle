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
  var right: Double { x + width }
  var finish: Double { end + gap }

  func tip(at t: Double) -> Double {
    guard let i = words.firstIndex(where: { t < $0.end }) else { return right }
    let w = words[i]
    if i > 0 && t < w.start {
      let previous = words[i - 1]
      return mix(previous.right, w.left, (t - previous.end) / (w.start - previous.end))
    }
    let u = unit((t - w.start) / (w.end - w.start))
    return mix(w.left, w.right, 0.68 * u + 0.32 * ease(u))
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
  let font: NSFont
  let lines: [Line]
  let duration: Double
  let passes: Int
  let home: Double
  static let inset = 105.0
  static let margin = 58.0

  init(width: Double, phrases: [Phrase] = Phrase.demo) {
    let plain = NSFont.systemFont(ofSize: 22, weight: .bold)
    let face =
      NSFont(
        descriptor: plain.fontDescriptor.withDesign(.rounded) ?? plain.fontDescriptor, size: 22)
      ?? plain
    font = face
    let room = width - Self.inset - Self.margin
    precondition(room > 0)
    home = Self.inset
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
    var x = Self.inset
    var pass = 0
    var t = 0.0
    var result = [Line]()
    let gap = 32.0
    for (i, piece) in pieces.enumerated() {
      let (text, beats) = piece
      let line = shape(text)
      let w = measure(text)
      if x > Self.inset && x + w > width - Self.margin {
        x = Self.inset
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
        i + 1 == pieces.count || x + w + gap + measure(pieces[i + 1].0) > width - Self.margin
      let pause = wraps ? 0.0 : 0.23
      result.append(
        Line(text: text, x: x, width: w, start: start, end: t, pass: pass, words: words, gap: pause)
      )
      t += pause
      x += w + gap
    }
    lines = result
    duration = t
    passes = pass + 1
  }

  func cue(at seconds: Double) -> Cue {
    let loop = Int(seconds / duration)
    let t = seconds.truncatingRemainder(dividingBy: duration)
    let i = lines.firstIndex { $0.finish > t } ?? lines.count - 1
    let line = lines[i]
    let next = lines[(i + 1) % lines.count]
    let start = lines.firstIndex { $0.pass == line.pass }!
    let last = lines.last { $0.pass == line.pass }!
    let wraps = line.gap == 0
    let tip =
      t < line.end || wraps
      ? line.tip(at: t) : mix(line.right, next.x, ease((t - line.end) / line.gap))
    let old = start == 0 ? (loop == 0 ? nil : lines.count - 1) : start - 1
    let word = line.words.first { t < $0.end }
    let lift =
      word.map { w in
        sin(Double.pi * unit((t - w.start) / (w.end - w.start)))
          * unit((w.end - w.start - 0.46) / 0.42)
      } ?? 0
    return Cue(
      index: i, artist: (loop * passes + line.pass).isMultiple(of: 2) ? .pencil : .brush,
      time: t, tip: tip, passAge: t - lines[start].start, passStart: lines[start].start,
      passEnd: last.end, oldIndex: old, wraps: wraps, lift: lift)
  }
}
