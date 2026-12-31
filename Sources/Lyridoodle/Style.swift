import AppKit

struct Style: Codable, Equatable {
  static let byGenre = "By genre"
  static let fonts = [byGenre] + Typeface.all.map(\.name)
  /// Looks saved by the first builds had other names.
  static func currentFace(_ name: String) -> String {
    if fonts.contains(name) { return name }
    switch name {
    case "Sketch", "Journal": return "Verse"
    case "System", "Classic", "Poster": return "Essay"
    case "Air": return "Poem"
    default: return "Novel"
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
    ("Pop", "Novel", ["pop", "流行", "ポップ"]),
    ("Folk", "Poem", ["acoustic", "folk", "singer", "songwriter", "民谣", "民謠", "フォーク"]),
    ("Jazz", "Sonnet", ["jazz", "blues", "爵士", "ジャズ"]),
    ("Classical", "Sonnet", ["classical", "orchestral", "soundtrack", "古典", "原声", "原聲", "クラシック"]),
    ("R&B", "Verse", ["r&b", "rnb", "soul", "rhythm and blues", "节奏布鲁斯", "節奏藍調"]),
    ("Rock", "Essay", ["rock", "metal", "punk", "摇滚", "搖滾", "ロック"]),
    ("Hip-Hop", "Column", ["hip-hop", "hip hop", "hiphop", "rap", "说唱", "說唱", "嘻哈", "ヒップホップ"]),
    ("Indie", "Verse", ["indie", "alternative", "独立", "獨立", "インディー"]),
    ("Electronic", "Column", ["ambient", "electronic", "dance", "house", "techno", "edm", "电子", "電子"]),
    ("Country", "Poem", ["country", "乡村", "鄉村", "カントリー"]),
    ("Other", "Novel", [])
  ]
  var family = byGenre
  var size = 22.0
  var ink = colors[0].1
  var automatic = true
  // Optional fields keep looks saved by earlier versions intact.
  var assignments: [String: String]?
  var manualFamily: String?

  mutating func chooseByGenre(_ enabled: Bool, fallback: String) {
    if enabled {
      if family != Self.byGenre { manualFamily = family }
      family = Self.byGenre
    } else {
      family = manualFamily ?? fallback
    }
  }

  var wash: Int?
  var endInk: Int?
  /// Only the words. The two of them have the day off.
  var doodless: Bool?
  var paintEnd: Int { endInk ?? ink }
  /// Album colors, unless a paint was picked by hand. "Per song" was a
  /// choice of its own once, and is now what happens without a cover.
  var useArtwork: Bool { automatic }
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
    s.assignments = s.assignments?.mapValues(currentFace).filter { $0.value != Self.byGenre }
    s.endInk = nil
    return s
  }
  func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "Lettering") }

  static func group(_ genre: String) -> Int {
    let key = genre.lowercased()
      .replacingOccurrences(of: "‑", with: "-")
      .replacingOccurrences(of: "–", with: "-")
      .replacingOccurrences(of: "r & b", with: "r&b")
      .replacingOccurrences(of: "rhythm & blues", with: "rhythm and blues")
    // Match a full genre before its components, e.g. Rhythm and Blues before Blues.
    if let exact = genres.firstIndex(where: { $0.tags.contains(key) }) { return exact }
    // Prefer specific subgenres such as indie pop over generic pop.
    return genres.indices.dropFirst().first { i in genres[i].tags.contains { key.contains($0) } }
      ?? (genres[0].tags.contains { key.contains($0) } ? 0 : genres.count - 1)
  }
  static func typeface(for genre: String) -> String { genres[group(genre)].face }
  func mapped(_ i: Int) -> String { assignments?[Self.genres[i].name] ?? Self.genres[i].face }
  func forSong(_ song: Recording?, cover: Pigment? = nil) -> Style {
    var s = self
    if family == Self.byGenre { s.family = mapped(Self.group(song?.genre ?? "")) }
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
  var font: NSFont { Typeface.named(family).font(size) }
  /// For the name of the artist.
  func signature(_ size: Double) -> NSFont { Typeface.named(family).signature(size) }

  static func rgb(_ value: Int) -> F4 {
    F4(
      Float((value >> 16) & 255) / 255, Float((value >> 8) & 255) / 255, Float(value & 255) / 255, 1
    )
  }
  static func color(_ value: Int) -> NSColor {
    let v = rgb(value)
    return NSColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1)
  }
}
