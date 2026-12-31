import AppKit
import ImageIO

struct Pigment: Equatable, Sendable {
  let first, last: Int

  /// The color people remember is the vivid one, not the one that covers most
  /// of the picture. A red figure under a dark sky makes a red song.
  static func palette(_ pixels: [UInt8]) -> Pigment? {
    let count = 36
    var weight = [Double](repeating: 0, count: count)
    var sums = [SIMD3<Double>](repeating: .zero, count: count)
    for i in stride(from: 0, to: pixels.count - 3, by: 4) where pixels[i + 3] > 200 {
      let c = Lab(red: pixels[i], green: pixels[i + 1], blue: pixels[i + 2])
      guard c.chroma > 0.035 else { continue }
      let strength = pow(c.chroma, 2.2) * ease((c.light - 0.12) / 0.4)
      let bin = Int((c.hue / (2 * .pi) * Double(count)).rounded(.down)) % count
      weight[bin] += strength
      sums[bin] += SIMD3(c.light, c.a, c.b) * strength
    }
    /// A color and its neighbors, as one.
    func family(_ i: Int) -> (weight: Double, color: Lab) {
      let near = [-1, 0, 1].map { (i + $0 + count) % count }
      let total = near.reduce(0) { $0 + weight[$1] }
      let sum = near.reduce(SIMD3<Double>.zero) { $0 + sums[$1] } / max(1e-9, total)
      return (total, Lab(light: sum.x, a: sum.y, b: sum.z))
    }
    let families = (0..<count).map(family)
    guard let lead = families.max(by: { $0.weight < $1.weight }),
      lead.weight > 0.00004 * Double(pixels.count / 4)
    else { return nil }
    let start = lead.color.hue
    func turn(to hue: Double) -> Double { remainder(hue - start, 2 * .pi) }
    // A second color, if the cover has one. The way there never crosses gray.
    let second = families.filter { abs(turn(to: $0.color.hue)) > 0.5 }.max { $0.weight < $1.weight }
    var way = 0.42, depth = lead.color.chroma * 0.8
    if let second, second.weight > lead.weight * 0.05 {
      way = max(-1.15, min(1.15, turn(to: second.color.hue)))
      depth = max(depth, second.color.chroma)
    } else if start > 1.75, start < 4.6 {
      way = -0.42  // Greens get fresher towards yellow, reds warmer.
    }
    // As deep as on the cover, and light enough for the dark outline.
    func paint(_ hue: Double, _ chroma: Double, _ light: Double) -> Int {
      Lab(light: light, chroma: max(0.115, min(0.2, chroma)), hue: hue).hex
    }
    let light = max(0.755, min(0.86, lead.color.light))
    return Pigment(
      first: paint(start, lead.color.chroma * 1.5, light),
      last: paint(start + way, depth * 1.3, min(0.9, light + 0.075)))
  }

  /// The cover never leaves this Mac. It is looked at once, very small.
  static func cover(_ data: Data) -> Pigment? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceThumbnailMaxPixelSize: 40,
        ] as CFDictionary),
      let ctx = CGContext(
        data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
      let base = ctx.data
    else { return nil }
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: 32, height: 32))
    return palette(
      Array(UnsafeBufferPointer(start: base.assumingMemoryBound(to: UInt8.self), count: 4096)))
  }
}

/// Oklab, where the same step looks the same in every color.
struct Lab {
  var light, a, b: Double
  var chroma: Double { (a * a + b * b).squareRoot() }
  var hue: Double { let h = atan2(b, a); return h < 0 ? h + 2 * .pi : h }

  init(light: Double, a: Double, b: Double) { (self.light, self.a, self.b) = (light, a, b) }
  init(light: Double, chroma: Double, hue: Double) {
    self.init(light: light, a: chroma * cos(hue), b: chroma * sin(hue))
  }
  init(red: UInt8, green: UInt8, blue: UInt8) {
    func linear(_ x: UInt8) -> Double {
      let v = Double(x) / 255
      return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    let r = linear(red), g = linear(green), b = linear(blue)
    let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    self.init(
      light: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
  }
  /// On the screen. Too much color for it loses chroma, never its hue.
  var hex: Int {
    var c = self
    for _ in 0..<40 {
      let rgb = c.linear
      if rgb.min() > -0.0005, rgb.max() < 1.0005 { break }
      (c.a, c.b) = (c.a * 0.96, c.b * 0.96)
    }
    let rgb = c.linear
    return [rgb.x, rgb.y, rgb.z].reduce(0) { sum, v in
      let x = unit(v)
      let y = x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
      return (sum << 8) + Int((255 * y).rounded())
    }
  }
  private var linear: SIMD3<Double> {
    let l = pow(light + 0.3963377774 * a + 0.2158037573 * b, 3)
    let m = pow(light - 0.1055613458 * a - 0.0638541728 * b, 3)
    let s = pow(light - 0.0894841775 * a - 1.2914855480 * b, 3)
    return SIMD3(
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
  }
}
