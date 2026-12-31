import AppKit
import CoreText

/// The hands the animals can write in. The first six are quiet and come with
/// macOS. The others have more to say, and travel with the app.
struct Typeface: Sendable {
  let name: String
  let label: String
  /// A face of macOS, or a file in App/Fonts.
  private let source: String
  private var axes: [String: Double] = [:]
  /// Evens out how large the small letters look next to each other.
  private let scale: Double
  private let italic: String
  let fancy: Bool

  static let all: [Typeface] = [
    .init(name: "Novel", label: "Georgia", source: "Georgia-Bold", scale: 1.045, italic: "Georgia-BoldItalic"),
    .init(name: "Poem", label: "Palatino", source: "Palatino-Bold", scale: 1.04, italic: "Palatino-BoldItalic"),
    .init(name: "Verse", label: "Palatino Italic", source: "Palatino-BoldItalic", scale: 1.055, italic: "Palatino-Bold"),
    .init(name: "Column", label: "New York", source: "", scale: 1.065, italic: "Georgia-BoldItalic"),
    .init(name: "Essay", label: "Charter", source: "Charter-Bold", scale: 1.06, italic: "Charter-BoldItalic"),
    .init(
      name: "Sonnet", label: "Baskerville", source: "Baskerville-SemiBold", scale: 1.15,
      italic: "Baskerville-SemiBoldItalic"),
    .init(
      name: "Butter", label: "Fraunces", source: "Fraunces.ttf",
      axes: ["wght": 780, "SOFT": 100, "WONK": 1, "opsz": 72], scale: 1.09,
      italic: "FrauncesItalic.ttf", fancy: true),
    .init(
      name: "Valentine", label: "Fraunces Italic", source: "FrauncesItalic.ttf",
      axes: ["wght": 700, "SOFT": 100, "WONK": 1, "opsz": 72], scale: 1.11, italic: "Fraunces.ttf",
      fancy: true),
    .init(
      name: "Fable", label: "Berkshire Swash", source: "Berkshire.ttf", scale: 1.13,
      italic: "Palatino-BoldItalic", fancy: true),
    .init(
      name: "Marquee", label: "Limelight", source: "Limelight.ttf", scale: 1.0,
      italic: "PlayfairItalic.ttf", fancy: true),
    .init(
      name: "Opera", label: "Playfair Display Italic", source: "PlayfairItalic.ttf",
      axes: ["wght": 800], scale: 1.03, italic: "Baskerville-SemiBold", fancy: true),
    .init(
      name: "Gothic", label: "Grenze Gotisch", source: "GrenzeGotisch.ttf", axes: ["wght": 700],
      scale: 1.24, italic: "Palatino-BoldItalic", fancy: true),
  ]
  private init(
    name: String, label: String, source: String, axes: [String: Double] = [:], scale: Double,
    italic: String, fancy: Bool = false
  ) {
    self.name = name
    self.label = label
    self.source = source
    self.axes = axes
    self.scale = scale
    self.italic = italic
    self.fancy = fancy
  }
  static func named(_ name: String) -> Typeface { all.first { $0.name == name } ?? all[0] }

  func font(_ size: Double) -> NSFont {
    let points = (size * scale * 2).rounded() / 2
    if source.isEmpty {
      let base = NSFont.systemFont(ofSize: points, weight: .semibold)
      return base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: points) }
        ?? base
    }
    return Self.load(source, axes, points)
  }
  func signature(_ size: Double) -> NSFont {
    let weight = ["wght": 640.0, "SOFT": 100, "opsz": 40]
    return Self.load(italic, italic.hasSuffix(".ttf") ? weight : [:], size)
  }

  // MARK: Files

  private static let folder: URL = {
    let bundled = Bundle.main.resourceURL?.appending(path: "Fonts")
    if let bundled, FileManager.default.fileExists(atPath: bundled.path) { return bundled }
    return URL(fileURLWithPath: "App/Fonts")  // While developing.
  }()
  // Filled once, and font descriptors never change.
  nonisolated(unsafe) private static let files: [String: CTFontDescriptor] = {
    var found = [String: CTFontDescriptor]()
    let urls = try? FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil)
    for url in urls ?? [] where url.pathExtension == "ttf" {
      let all = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
      if let first = all?.first { found[url.lastPathComponent] = first }
    }
    return found
  }()
  private static func load(_ source: String, _ axes: [String: Double], _ size: Double) -> NSFont {
    let plain = NSFont(name: "Georgia-Bold", size: size) ?? .boldSystemFont(ofSize: size)
    guard source.hasSuffix(".ttf") else { return NSFont(name: source, size: size) ?? plain }
    guard let file = files[source] else { return plain }
    let known = Set(
      (CTFontCopyVariationAxes(CTFontCreateWithFontDescriptor(file, size, nil)) as? [[String: Any]]
        ?? []).compactMap { $0[kCTFontVariationAxisIdentifierKey as String] as? Int })
    var variation = [NSNumber: NSNumber]()
    for (tag, value) in axes {
      let id = tag.utf8.reduce(0) { $0 << 8 + Int($1) }
      if known.contains(id) { variation[NSNumber(value: id)] = NSNumber(value: value) }
    }
    let chosen =
      variation.isEmpty
      ? file
      : CTFontDescriptorCreateCopyWithAttributes(
        file, [kCTFontVariationAttribute: variation] as CFDictionary)
    return CTFontCreateWithFontDescriptor(chosen, size, nil) as NSFont
  }
}

extension Typeface {
  /// Keep full-width glyphs at the selected reading size. The scale on a
  /// Latin face compensates for its x-height, which doesn't apply to kanji.
  /// Use the same runs for line breaking, the moving tip and both paint layers.
  static func line(_ text: String, font: NSFont, size: Double, color: NSColor? = nil) -> CTLine {
    var attributes: [NSAttributedString.Key: Any] = [.font: font]
    if let color { attributes[.foregroundColor] = color }
    guard text.utf8.contains(where: { $0 >= 0xE3 }) else {
      return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }
    let value = NSMutableAttributedString(string: text, attributes: attributes)
    let japanese = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
    let cjk = NSFont(descriptor: font.fontDescriptor, size: size) ?? font
    var start: Int?, offset = 0
    func finish() {
      guard let lower = start else { return }
      let range = NSRange(location: lower, length: offset - lower)
      value.addAttribute(.font, value: cjk, range: range)
      if japanese {
        value.addAttribute(NSAttributedString.Key(kCTLanguageAttributeName as String), value: "ja", range: range)
      }
      start = nil
    }
    for character in text {
      switch character.unicodeScalars.first!.value {
      case 0x3000...0x30FF, 0x3100...0x312F, 0x3400...0x9FFF, 0xAC00...0xD7AF,
           0xF900...0xFAFF, 0xFF01...0xFF60, 0x20000...0x323AF:
        if start == nil { start = offset }
      default: finish()
      }
      offset += character.utf16.count
    }
    finish()
    return CTLineCreateWithAttributedString(value)
  }
}
