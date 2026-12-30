import AVFoundation
import AppKit
import ImageIO

struct Pigment: Equatable, Sendable {
  let first, last: Int

  // Consider hue families, rather than picking the single most common pixel
  // (often the border). Keep both stops light enough for the lettering.
  static func palette(_ pixels: [UInt8]) -> Pigment? {
    var bins = [Double](repeating: 0, count: 24)
    for i in stride(from: 0, to: pixels.count - 3, by: 4) where pixels[i + 3] > 200 {
      let r = Double(pixels[i]) / 255
      let g = Double(pixels[i + 1]) / 255
      let b = Double(pixels[i + 2]) / 255
      let v = max(r, g, b)
      let chroma = v - min(r, g, b)
      guard chroma > 0.065, v > 0.16 else { continue }
      let h = v == r ? (g - b) / chroma : (v == g ? 2 + (b - r) / chroma : 4 + (r - g) / chroma)
      bins[(Int((h * 4).rounded()) + 24) % 24] += chroma
    }
    guard let primary = bins.indices.max(by: { bins[$0] < bins[$1] }), bins[primary] > 1 else {
      return nil
    }
    let adjacent = bins.indices.filter { i in
      let d = min(abs(i - primary), 24 - abs(i - primary))
      return (2...5).contains(d) && bins[i] > bins[primary] * 0.15
    }
    let accent = adjacent.max(by: { bins[$0] < bins[$1] }) ?? ((primary + 2) % 24)
    func rgb(_ bin: Int, _ sat: Double) -> Int {
      let h = Double(bin) / 4
      let x = 1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)
      let c = [[1, x, 0], [x, 1, 0], [0, 1, x], [0, x, 1], [x, 0, 1], [1, 0, x]][Int(h)]
      return c.reduce(0) { ($0 << 8) + Int(255 * (1 - sat + sat * $1)) }
    }
    return Pigment(first: rgb(primary, 0.43), last: rgb(accent, 0.32))
  }

  // Only inspect embedded pictures in local files. No artwork URL, Music
  // catalogue search, or Apple event requesting a cloud artwork download.
  static func embedded(in url: URL) async -> Pigment? {
    guard url.isFileURL,
      let info = try? url.resourceValues(forKeys: [
        .isRegularFileKey, .volumeIsLocalKey, .isUbiquitousItemKey,
      ]),
      info.isRegularFile == true, info.volumeIsLocal == true, info.isUbiquitousItem != true,
      let metadata = try? await AVURLAsset(url: url).load(.commonMetadata),
      let item = metadata.first(where: { $0.commonKey == .commonKeyArtwork }),
      let data = try? await item.load(.dataValue), !Task.isCancelled,
      let source = CGImageSourceCreateWithData(data as CFData, nil),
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
