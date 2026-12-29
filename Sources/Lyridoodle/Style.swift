import AppKit

struct Style: Codable {
  static let fonts = ["By genre", "Rounded", "Classic", "Journal", "Novel", "Poster"]
  static let sizes = [18.0, 22, 27]
  static let colors = [
    ("Lagoon", 0x43D3FF), ("Melon", 0xFF976D), ("Honey", 0xFFDA61),
    ("Mint", 0x5BE9BA), ("Iris", 0xC3A1FF), ("Peony", 0xFF83AC),
  ]
  var family = "By genre"
  var size = 22.0
  var ink = colors[0].1
  var automatic = true
  var paper: Int { 0xFFFCF5 }
  var edge: NSColor {
    // Keep enough blue-black under pale lettering on bright wallpaper.
    Self.color(0x121225).blended(withFraction: 0.055, of: Self.color(ink))!
  }
  var weight: Double { max(1.16, size * 0.057) }
  var preview: Double { 0.7 }

  // Retain the closest equivalent when migrating a look from the prototype.
  static var saved: Style {
    guard let data = UserDefaults.standard.data(forKey: "Lettering"),
      var s = try? JSONDecoder().decode(Style.self, from: data)
    else { return Style() }
    if !fonts.contains(s.family) { s.family = s.family == "System" ? "Classic" : "Rounded" }
    s.size = sizes.min { abs(s.size - $0) < abs(s.size - $1) } ?? 22
    func distance(_ x: Int) -> Float {
      let d = rgb(x) - rgb(s.ink)
      return (d * d).sum()
    }
    s.ink = colors.min { distance($0.1) < distance($1.1) }!.1
    return s
  }
  func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "Lettering") }

  static func typeface(for genre: String) -> String {
    let tag = genre.lowercased()
    func has(_ choices: String...) -> Bool { choices.contains { tag.contains($0) } }
    if has("jazz", "classical", "orchestral", "blues", "soul", "soundtrack", "古典", "爵士") {
      return "Novel"
    }
    if has("acoustic", "folk", "singer", "songwriter", "country", "indie", "民谣", "民謠") {
      return "Journal"
    }
    if has("rock", "metal", "punk", "hip-hop", "hip hop", "rap", "摇滚", "搖滾") { return "Poster" }
    if has("ambient", "electronic", "dance", "house", "techno", "电子", "電子") { return "Classic" }
    return "Rounded"
  }

  func forSong(_ song: Recording?) -> Style {
    var s = self
    if family == "By genre" { s.family = Self.typeface(for: song?.genre ?? "") }
    if automatic { s.ink = Self.colors[song?.paletteIndex ?? 0].1 }
    return s
  }

  var font: NSFont {
    let system = NSFont.systemFont(ofSize: size, weight: .bold)
    switch family {
    case "Classic": return system
    case "Journal": return NSFont(name: "Noteworthy-Bold", size: size) ?? system
    case "Novel": return NSFont(name: "Georgia-Bold", size: size) ?? system
    case "Poster": return NSFont(name: "Futura-Bold", size: size) ?? system
    default:
      return NSFont(
        descriptor: system.fontDescriptor.withDesign(.rounded) ?? system.fontDescriptor, size: size)
        ?? system
    }
  }

  static func rgb(_ value: Int) -> F4 {
    F4(
      Float((value >> 16) & 255) / 255, Float((value >> 8) & 255) / 255, Float(value & 255) / 255, 1
    )
  }
  static func adaptive(_ light: Int, _ dark: Int) -> NSColor {
    NSColor(name: nil) { appearance in
      color(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
    }
  }
  static func color(_ value: Int) -> NSColor {
    let v = rgb(value)
    return NSColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1)
  }
}

/// Fictional tracks for trying the automatic choices before connecting Music.
/// These are passed only to the local style resolver.
enum Sampler {
  static let tracks = [
    ("Pop", "Tin Roof Choir"),
    ("Folk", "Paper Boats"),
    ("Jazz", "Little Stars"),
    ("Rock", "The Apricot Sea"),
  ].map { Recording(title: $0.1, artist: "Lyridoodle", duration: 6, genre: $0.0) }

  static func phrases(for font: NSFont) -> [Phrase] {
    let words = [
      Phrase("A moon inside my shoe", [0.28, 0.76, 0.61, 0.32, 0.84]),
      Phrase("A star beneath your paw", [0.32, 0.75, 0.59, 0.31, 0.85]),
    ]
    if words.allSatisfy({
      ($0.words.joined(separator: " ") as NSString).size(withAttributes: [.font: font]).width < 335
    }) {
      return words
    }
    return [
      Phrase("A moonlit paw", [0.46, 1.2, 1.15]),
      Phrase("A silver tail", [0.46, 1.2, 1.16]),
    ]
  }
}
