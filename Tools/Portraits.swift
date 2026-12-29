import AppKit
import IOSurface
import ImageIO
import Metal

// Off-screen proofs made with the live renderer. No desktop capture.
@main @MainActor struct Portraits {
  static let score = Score(width: 1670)
  static func pose(_ time: Double, other: Bool = false) -> Pose {
    let cue = score.cue(at: time)
    return other ? .partner(cue, score: score, clock: time) : .writer(cue, clock: time)
  }
  static func render(_ actors: [Pose], scale: Int, columns: Int, painter: Painter) -> CGImage {
    let w = Painter.width * scale
    let h = Painter.height * scale
    let ctx = CGContext(
      data: nil, width: w * columns, height: h * ((actors.count + columns - 1) / columns),
      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(NSColor(srgbRed: 0.978, green: 0.952, blue: 0.921, alpha: 1).cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
    for (i, actor) in actors.enumerated() {
      let layer = CALayer()
      painter.render([(actor, layer)])
      let cmd = painter.queue.makeCommandBuffer()!
      cmd.commit()
      cmd.waitUntilCompleted()
      let surface = layer.contents as! IOSurface
      surface.lock(options: .readOnly, seed: nil)
      let bytes = Data(bytes: surface.baseAddress, count: surface.height * surface.bytesPerRow)
      surface.unlock(options: .readOnly, seed: nil)
      let image = CGImage(
        width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: surface.bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: [
          .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
        ], provider: CGDataProvider(data: bytes as CFData)!, decode: nil, shouldInterpolate: true,
        intent: .defaultIntent)!
      ctx.draw(
        image,
        in: CGRect(x: (i % columns) * w, y: ctx.height - (i / columns + 1) * h, width: w, height: h)
      )
    }
    return ctx.makeImage()!
  }
  static func main() throws {
    _ = NSApplication.shared
    let folder = URL(fileURLWithPath: "build/portraits")
    let name = CommandLine.arguments.dropFirst().first ?? "study"
    let scale = 7
    let painter = try Painter(scale: scale)
    let idleDog = Pose(artist: .pencil, center: 0, clock: 1, travel: 0, writing: 0, stride: 0)
    let idleFox = Pose(artist: .brush, center: 0, clock: 1, travel: 0, writing: 0, stride: 0)
    let pairs = [
      idleDog, idleFox, pose(1.3), pose(11.6), pose(2.93), pose(13.42), pose(11, other: true),
      pose(21.4, other: true),
    ]
    let pic = render(pairs, scale: scale, columns: 2, painter: painter)
    try NSBitmapImageRep(cgImage: pic).representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent(name + ".png"))
    let actual = render(pairs, scale: 2, columns: 2, painter: try Painter(scale: 2))
    try NSBitmapImageRep(cgImage: actual).representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent("Retina.png"))
    let turns = [10.18, 10.29, 10.36, 10.47, 10.55, 20.55, 20.72, 20.90].map {
      pose($0, other: true)
    }
    let contact = render(turns, scale: 3, columns: 4, painter: try Painter(scale: 3))
    try NSBitmapImageRep(cgImage: contact).representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent("Turns.png"))
    if CommandLine.arguments.contains("--motion") {
      let size = 4
      let p = try Painter(scale: size)
      let count = 144
      let dest = CGImageDestinationCreateWithURL(
        folder.appendingPathComponent("motion.gif") as CFURL, "com.compuserve.gif" as CFString,
        count, nil)!
      CGImageDestinationSetProperties(
        dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
      for frame in 0..<count {
        autoreleasepool {
          let t = Double(frame) * 0.04
          let live = [
            pose(t), pose(10.18 + t), pose(9.65 + t, other: t >= 0.53),
            pose(20.0 + t, other: t >= 0.53),
          ]
          let image = render(live, scale: size, columns: 2, painter: p)
          CGImageDestinationAddImage(
            dest, image,
            [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.04]] as CFDictionary)
        }
      }
      guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }
  }
}
