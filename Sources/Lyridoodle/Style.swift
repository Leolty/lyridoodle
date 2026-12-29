import AppKit

struct Style: Codable {
  var family = "SF Rounded"
  var size = 22.0
  var ink = 0x31CDFF
  var paper = 0xFFFCF5
  var outline = 0x141727
  var weight = 1.5
  var automatic = true
  var preview = 0.67
  static var saved: Style {
    guard let data = UserDefaults.standard.data(forKey: "Lettering"),
      let s = try? JSONDecoder().decode(Style.self, from: data)
    else { return Style() }
    return s
  }
  func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "Lettering") }
  func forSong(_ song: Recording?) -> Style {
    guard automatic, let song else { return self }
    var s = self
    s.ink = [0x31CDFF, 0xFFAC6B, 0x61EBCA, 0xFF88B3, 0xC5A6FF, 0xFFDC73][song.paletteIndex]
    return s
  }
  var font: NSFont {
    let system = NSFont.systemFont(ofSize: size, weight: .bold)
    if family == "SF Rounded" {
      return NSFont(
        descriptor: system.fontDescriptor.withDesign(.rounded) ?? system.fontDescriptor, size: size)
        ?? system
    }
    if family == "System" { return system }
    return NSFontManager.shared.font(
      withFamily: family, traits: .boldFontMask, weight: 8, size: size)
      ?? NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) ?? system
  }
  static func rgb(_ value: Int) -> F4 {
    F4(
      Float((value >> 16) & 255) / 255, Float((value >> 8) & 255) / 255, Float(value & 255) / 255, 1
    )
  }
  static func color(_ value: Int) -> NSColor {
    let v = rgb(value)
    return NSColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1)
  }
  static func hex(_ color: NSColor) -> Int {
    guard let c = color.usingColorSpace(.sRGB) else { return 0 }
    return (Int(round(c.redComponent * 255)) << 16) | (Int(round(c.greenComponent * 255)) << 8)
      | Int(round(c.blueComponent * 255))
  }
  func edge(for value: Int) -> NSColor {
    func luminance(_ value: Int) -> Float {
      let c = Style.rgb(value)
      return 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z
    }
    let v = luminance(value)
    if abs(v - luminance(outline)) < 0.35 { return v > 0.52 ? .black : .white }
    return Style.color(outline)
  }
}
