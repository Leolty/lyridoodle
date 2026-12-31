import AppKit
import Testing

@testable import Lyridoodle

private let song = Recording(
  title: "Dots + Dashes", artist: "Poppy & Co", duration: 18, genre: "Jazz")

@Test func paintFromTheCover() throws {
  let pixels = Array(repeating: [204, 42, 70, 255] as [UInt8], count: 64).flatMap { $0 }
  let ink = try #require(Pigment.palette(pixels))
  #expect(Pigment.palette(Array(repeating: 255, count: 1024)) == nil)
  let style = Style().forSong(song, cover: ink)
  #expect(style.tint(at: 0) == ink.first && style.tint(at: 1) == ink.last)
  #expect(style.tint(at: 0.5) != ink.first)
  // Without a cover, a song still has a color of its own. A picked paint wins.
  #expect(Style().forSong(song).ink == Style.colors[song.paletteIndex].1)
  #expect(Style(automatic: false).forSong(song, cover: ink).ink == Style().ink)
}

@Test func letteringByGenre() {
  #expect(Style().forSong(song).family == "Sonnet")
  #expect(Style(assignments: ["Jazz": "Verse"]).forSong(song).family == "Verse")
  #expect(Style(family: "Opera").forSong(song).family == "Opera")
  #expect(Style.typeface(for: "Indie Folk") == Style.typeface(for: "Folk"))
  #expect(Style.typeface(for: "Punk Rock") == "Essay")
  #expect(Style.typeface(for: "") == "Novel")
  #expect(Style.typeface(for: "Hip‑Hop") == "Column")
  #expect(Style.typeface(for: "R & B") == "Verse")
  #expect(Style.typeface(for: "Rhythm & Blues") == "Verse")
  #expect(Style.typeface(for: "Blues") == "Sonnet")
  #expect(Style.typeface(for: "华语流行") == "Novel")
  #expect(Style.typeface(for: "ジャズ") == "Sonnet")
  #expect(Style.typeface(for: "乡村") == "Poem")
  for genre in Style.genres {
    #expect(Typeface.all.contains { $0.name == genre.face && !$0.fancy })
  }
  #expect(Style(assignments: ["Jazz": "Marquee"]).forSong(song).family == "Marquee")
}

@Test func looksOfEarlierVersions() throws {
  let old = try JSONDecoder().decode(
    Style.self, from: Data(#"{"family":"Novel","size":22,"ink":12820991,"automatic":false}"#.utf8))
  #expect(old.forSong(song).ink == old.ink)
  #expect(Style.currentFace("Sketch") == "Verse" && Style.currentFace("Rounded") == "Novel")
}

@Test func everyFaceIsThere() {
  let fallback = NSFont(name: "Georgia-Bold", size: 20)!.fontName
  for face in Typeface.all where face.name != "Novel" {
    #expect(face.font(22).fontName != fallback, "\(face.name) is missing")
  }
}

@Test @MainActor func paintCanRewindAndFinish() throws {
  let score = Score(width: 740, sheet: Shape.normal.sheet)
  let line = score.lines[0]
  for who in [Artist.pencil, .brush] {
    let letters = Lettering(line, font: score.font, scale: 2, style: Style(), artist: who)
    letters.show(fill: line.x + 32, opacity: 1, time: line.start + 0.35)
    let edge = try #require(letters.color.mask as? CAShapeLayer)
    #expect(abs(edge.position.x - 32 - letters.pad) < 0.01)
    letters.show(fill: line.right, opacity: 1)
    #expect(letters.color.mask == nil && !letters.color.isHidden)
    letters.show(fill: -.infinity, opacity: 0.7)
    #expect(letters.color.isHidden)
    letters.show(fill: line.x + 32, opacity: 1, time: line.start + 0.35)
    #expect(letters.color.mask === edge)
  }
}

@Test @MainActor func edgesOfTheDock() {
  let inside: (CGFloat) -> Bool = { (29..<1699).contains($0) }
  #expect(Dock.edge(outside: -1, inside: 864, contains: inside) == 29)
  #expect(Dock.edge(outside: 1728, inside: 864, contains: inside) == 1698)
}

/// Nobody can come out without a Dock to stand on. The menu says what to change.
@Test @MainActor func dockThatCannotBeUsed() {
  #expect(Dock.problem(nil) == nil)
  #expect(Dock.problem(["orientation": "bottom", "autohide": false]) == nil)
  #expect(Dock.problem(["orientation": "left"])?.contains("bottom") == true)
  #expect(Dock.problem(["autohide": true])?.contains("hiding") == true)
}

/// A small vivid figure under a big dark sky gives the song its color.
@Test func theVividColorWins() throws {
  let sky = Array(repeating: [12, 34, 54, 255] as [UInt8], count: 850)
  let figure = Array(repeating: [190, 24, 30, 255] as [UInt8], count: 150)
  let paint = try #require(Pigment.palette((sky + figure).flatMap { $0 }))
  for ink in [paint.first, paint.last] {
    let (r, g, b) = ((ink >> 16) & 255, (ink >> 8) & 255, ink & 255)
    #expect(r > g + 30, "red comes first")
    #expect(max(r, g, b) > 200, "light enough for a dark outline")
  }
  // Green stays green.
  let green = try #require(Pigment.palette(Array(repeating: [138, 206, 0, 255] as [UInt8], count: 64).flatMap { $0 }))
  #expect((green.first >> 8) & 255 > (green.first >> 16) & 255 && green.first & 255 < 60)
}

@Test @MainActor func onlyTheWords() throws {
  let style = Style(doodless: true)
  let back = try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(style))
  #expect(back.doodless == true && Style().doodless == nil)
  for shape in Shape.allCases {
    let score = Score(width: 900, sheet: shape.sheet, style: style, alone: true)
    for (i, line) in score.lines.enumerated() {
      #expect(abs(line.x + line.width / 2 - 450) <= 1, "in the middle")
      #expect(line.x >= 0 && line.right <= 900)
      let show = score.solo(i)
      #expect(show.enter < line.start && show.leave > show.enter)
      if i + 1 < score.lines.count { #expect(show.leave <= score.solo(i + 1).enter) }
    }
  }
}

@Test func rememberManualChoices() {
  var style = Style(family: "Poem", ink: Style.colors[5].1, automatic: false)
  style.chooseByGenre(true, fallback: "Novel")
  style.automatic = true
  let auto = style.forSong(song)
  style.chooseByGenre(false, fallback: auto.family)
  style.automatic = false
  #expect(style.forSong(song).family == "Poem")
  #expect(style.forSong(song).ink == Style.colors[5].1)
  #expect(style.wash == nil)
}

@Test func mixedScriptWidthsFollowReadingSize() {
  for size in Style.sizes {
    let text = "借一朵云"
    let families = Set(Style.genres.map(\.face))
    let widths = families.map { family in
      CTLineGetTypographicBounds(
        Typeface.line(text, font: Style(family: family, size: size).font, size: size), nil, nil, nil)
    }
    #expect(widths.max()! - widths.min()! < 1)
    for family in families {
      let style = Style(family: family, size: size)
      let tokens = Timings.estimate("借一朵云 Catch the blue 夕暮れ", from: 1, to: 6)
      let sheet = Sheet(rows: [LyricRow(tokens: tokens, exact: true)], source: "Test")
      let score = Score(width: 500, sheet: sheet, style: style)
      for line in score.lines {
        let painted = Typeface.line(line.text, font: score.font, size: size, color: .white)
        // A wrapped phrase keeps the trailing space in its timing tokens.
        // The layout measures only visible text, excluding that advance.
        let width = CTLineGetTypographicBounds(painted, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(painted)
        #expect(ceil(width) == line.width)
        #expect(line.right <= 500 - Score.margin)
      }
    }
  }
}
