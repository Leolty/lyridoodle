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
  #expect(Style().forSong(song).family == "Marquee")
  #expect(Style(assignments: ["Jazz": "Verse"]).forSong(song).family == "Verse")
  #expect(Style(family: "Opera").forSong(song).family == "Opera")
  #expect(Style.typeface(for: "Indie Folk") == Style.typeface(for: "Folk"))
  #expect(Style.typeface(for: "Punk Rock") == "Gothic")
  #expect(Style.typeface(for: "") == "Novel")
  for genre in Style.genres { #expect(Typeface.all.contains { $0.name == genre.face }) }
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
