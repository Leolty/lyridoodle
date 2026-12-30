import AppKit

struct Style: Codable {
  static let fonts = ["By genre", "Novel", "Poem", "Essay", "Sonnet", "Verse", "Column"]
  // Preserve per-genre customizations when migrating the old collection.
  static func currentFace(_ name:String) -> String {
    if fonts.contains(name) {return name}
    switch name {
    case "Sketch","Journal": return "Verse"
    case "System","Classic","Poster": return "Essay"
    case "Air": return "Poem"
    default:return "Novel"
    }
  }
  static let sizes = [18.0, 22, 27]
  static let colors = [
    ("Lagoon", 0x43D3FF), ("Melon", 0xFF976D), ("Honey", 0xFFDA61),
    ("Mint", 0x5BE9BA), ("Iris", 0xC3A1FF), ("Peony", 0xFF83AC),
  ]
  static let washes = [
    ("Hydrangea", 0x43D3FF, 0xC29AFF), ("Apricot", 0xFF976D, 0xFFCD80),
    ("Marigold", 0xFFDA61, 0xFFA473), ("Sea glass", 0x5BE9BA, 0x6BC9FF),
    ("Wisteria", 0xC3A1FF, 0xFF95C6), ("Rosewater", 0xFF83AC, 0xF9BD8D),
  ]
  static let genres: [(name: String, face: String, tags: [String])] = [
    ("Pop", "Column", ["pop","流行"]),
    ("Folk", "Poem", ["acoustic","folk","singer","songwriter","民谣","民謠"]),
    ("Jazz", "Novel", ["jazz","blues","爵士"]),
    ("Classical", "Sonnet", ["classical","orchestral","soundtrack","古典"]),
    ("R&B", "Verse", ["r&b","rnb","soul","rhythm and blues"]),
    ("Rock", "Essay", ["rock","metal","punk","摇滚","搖滾"]),
    ("Hip-Hop", "Essay", ["hip-hop","hip hop","rap","说唱","說唱"]),
    ("Indie", "Verse", ["indie","alternative","独立"]),
    ("Electronic", "Column", ["ambient","electronic","dance","house","techno","电子","電子"]),
    ("Country", "Poem", ["country"]),
    ("Other", "Novel", [])
  ]
  var family = "By genre"
  var size = 22.0
  var ink = colors[0].1
  var automatic = true
  // Optional fields keep looks saved by earlier versions intact.
  var assignments: [String: String]?
  var album: Bool?
  var wash: Int?
  var endInk: Int?
  var paintEnd: Int { endInk ?? ink }
  var useArtwork: Bool { automatic && album == true }
  var paper: Int { 0xFFFCF5 }
  var edge: NSColor {
    // Keep enough blue-black under pale lettering on bright wallpaper.
    Self.color(0x171528).blended(withFraction: 0.074, of: Self.color(ink))!
  }
  var weight: Double { max(1.05, size * 0.048) }
  var preview: Double { 0.7 }

  // Retain the closest equivalent when migrating a look from the prototype.
  static var saved: Style {
    guard let data = UserDefaults.standard.data(forKey: "Lettering"),
      var s = try? JSONDecoder().decode(Style.self, from: data)
    else { return Style() }
    s.family = currentFace(s.family)
    s.size = sizes.min { abs(s.size - $0) < abs(s.size - $1) } ?? 22
    func distance(_ x: Int) -> Float {
      let d = rgb(x) - rgb(s.ink)
      return (d * d).sum()
    }
    s.ink = colors.min { distance($0.1) < distance($1.1) }!.1
    if !Self.washes.indices.contains(s.wash ?? -1) { s.wash = nil }
    s.assignments = s.assignments?.mapValues(currentFace).filter { $0.value != "By genre" }
    s.endInk = nil
    return s
  }
  func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "Lettering") }

  static func group(_ genre: String) -> Int {
    let key = genre.lowercased()
    // Prefer specific subgenres such as indie pop over generic pop.
    return genres.indices.dropFirst().first { i in genres[i].tags.contains { key.contains($0) } }
      ?? (genres[0].tags.contains { key.contains($0) } ? 0 : genres.count - 1)
  }
  static func typeface(for genre: String) -> String { genres[group(genre)].face }
  func mapped(_ i: Int) -> String { assignments?[Self.genres[i].name] ?? Self.genres[i].face }
  func forSong(_ song: Recording?, cover: Pigment? = nil) -> Style {
    var s = self
    if family == "By genre" { s.family = mapped(Self.group(song?.genre ?? "")) }
    let i = automatic ? song?.paletteIndex ?? 0 : wash
    if let i, Self.washes.indices.contains(i) {
      let pair = Self.washes[i]
      s.ink = pair.1
      s.endInk = pair.2
    }
    if useArtwork, let cover {
      s.ink = cover.first
      s.endInk = cover.last
    }
    return s
  }
  func tint(at fraction: Double) -> Int {
    guard let endInk, endInk != ink else { return ink }
    let u = unit(fraction)
    func channel(_ shift: Int) -> Int {
      Int(mix(Double((ink >> shift) & 255), Double((endInk >> shift) & 255), u).rounded()) << shift
    }
    return channel(16) | channel(8) | channel(0)
  }
  var font: NSFont {
    let system = NSFont.systemFont(ofSize: size, weight: .bold)
    func face(_ name: String, _ optical: Double = 1) -> NSFont {
      NSFont(name: name, size: (size * optical * 2).rounded() / 2) ?? system
    }
    // Tune apparent lowercase height against Georgia at Dock scale.
    switch family {
    case "Poem": return face("Palatino-Bold",1.04)
    case "Essay": return face("Charter-Bold",1.06)
    case "Sonnet": return face("Baskerville-SemiBold",1.15)
    case "Verse": return face("Palatino-BoldItalic",1.055)
    case "Column":
      let base = NSFont.systemFont(ofSize:size,weight:.semibold)
      guard let design = base.fontDescriptor.withDesign(.serif) else {return face("Charter-Bold",1.06)}
      return NSFont(descriptor:design,size:(size*2.13).rounded()/2) ?? face("Georgia-Bold",1.045)
    default: return face("Georgia-Bold",1.045)
    }
  }
  var faceLabel:String {
    family == "Column" ? "New York Semibold" : font.displayName ?? family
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
