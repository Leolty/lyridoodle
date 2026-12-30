import AppKit
import IOSurface
import ImageIO
import Metal

// Off-screen proofs made with the live renderer. No desktop capture.
@main @MainActor struct Portraits {
  static let score = Score(width: 1670)
  static func pose(_ time: Double, other: Bool = false) -> Pose {
    let cue = score.cue(at: time)
    return other ? .relay(cue, score: score, clock: time) : .writer(cue, clock: time)
  }
  static func render(
    _ actors: [Pose], scale: Int, columns: Int, painter: Painter, transparent: Bool = false
  ) -> CGImage {
    let w = Painter.width * scale
    let h = Painter.height * scale
    let ctx = CGContext(
      data: nil, width: w * columns, height: h * ((actors.count + columns - 1) / columns),
      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if !transparent {
      ctx.setFillColor(NSColor(srgbRed: 0.978, green: 0.952, blue: 0.921, alpha: 1).cgColor)
      ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
      ctx.setFillColor(NSColor(srgbRed: 0.109, green: 0.124, blue: 0.19, alpha: 1).cgColor)
      ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: (ctx.height / h / 2) * h))
    }
    for (i, actor) in actors.enumerated() {
      let layer = CALayer()
      painter.render([(actor, layer)])
      let cmd = painter.queue.makeCommandBuffer()!
      cmd.commit()
      cmd.waitUntilCompleted()
      let surface = layer.contents as! IOSurface
      let image = read(surface)
      ctx.draw(
        image,
        in: CGRect(x: (i % columns) * w, y: ctx.height - (i / columns + 1) * h, width: w, height: h)
      )
    }
    return ctx.makeImage()!
  }
  static func read(_ surface: IOSurface) -> CGImage {
    let w = surface.width
    let h = surface.height
    surface.lock(options: .readOnly, seed: nil)
    let bytes = Data(bytes: surface.baseAddress, count: surface.height * surface.bytesPerRow)
    surface.unlock(options: .readOnly, seed: nil)
    return CGImage(
      width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: surface.bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: [
        .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
      ], provider: CGDataProvider(data: bytes as CFData)!, decode: nil, shouldInterpolate: true,
      intent: .defaultIntent)!

  }
  static func main() throws {
    _ = NSApplication.shared
    if CommandLine.arguments.contains("--compare") {
      try compare()
      return
    }
    if CommandLine.arguments.contains("--page") {
      try Page.render()
      return
    }
    if CommandLine.arguments.contains("--icon") {
      try Icon.generate()
      return
    }
    let folder = URL(fileURLWithPath: "build/portraits")
    let name = CommandLine.arguments.dropFirst().first ?? "study"
    let scale = 4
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
    func reaction(_ t: Double, _ state: Interlude) -> Pose {
      var actor = pose(t)
      actor.react(state, lead: true, width: 1670)
      return actor
    }
    let moments: [Interlude] = [
      .paused(1.16), .paused(2.08), .stopped(2.05), .stopped(Interlude.wake(.pencil) + 0.49),
      .stopped(Interlude.wake(.pencil) + 1.59),
    ]
    let expressions = render(
      moments.flatMap { [reaction(2.24, $0), reaction(12.25, $0)] }, scale: scale, columns: 2,
      painter: painter)
    try NSBitmapImageRep(cgImage: expressions).representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent("Acting.png"))
    let waking = [0.07, 0.15, 0.21, 0.26, 0.30, 0.54].flatMap { t in
      [
        reaction(2.24, .stopped(Interlude.wake(.pencil) + t)),
        reaction(12.25, .stopped(Interlude.wake(.brush) + t)),
      ]
    }
    let wake = render(waking, scale: 3, columns: 4, painter: try Painter(scale: 3))
    try NSBitmapImageRep(cgImage: wake).representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent("Waking.png"))
    if CommandLine.arguments.contains("--motion") {
      let size = 4
      let p = try Painter(scale: size)
      let count = 260
      let dest = CGImageDestinationCreateWithURL(
        folder.appendingPathComponent("motion.gif") as CFURL, "com.compuserve.gif" as CFString,
        count, nil)!
      CGImageDestinationSetProperties(
        dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
      for frame in 0..<count {
        autoreleasepool {
          let t = Double(frame) * 0.04
          let state: Interlude = t < 2.8 ? .paused(t) : .stopped(t - 2.8)
          let live = [
            pose(t), pose(10.18 + t), reaction(2.24, state), reaction(12.25, state),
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

  /// Freeze the same camera, head angles and clock on every run. Only the
  /// local report contains the two reference sheets. Nothing goes to docs/.
  private static func compare() throws {
    let folder = URL(fileURLWithPath: "build/comparison")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    func dataURL(_ bytes: Data) -> String { "data:image/png;base64," + bytes.base64EncodedString() }
    var pictures = [String: String]()
    for (key, file) in [
      ("slim", "Slim pencil dog and paintbrush fox-2.png"),
      ("sheet", "Refined pencil dachshund and fox turnaround-1.png"),
    ] {
      pictures[key] = dataURL(try Data(contentsOf: URL(fileURLWithPath: "art/" + file)))
    }
    let scale = 12
    let painter = try Painter(scale: scale)
    painter.paint = F4(0.12, 0.60, 0.94, 1)
    for (name, artist) in [("dog", Artist.pencil), ("fox", Artist.brush)] {
      let dog = artist == .pencil
      let idle = Pose(artist: artist, center: 0, clock: 1, travel: 0, writing: 0, stride: 0)
      func standing(_ degrees: Double, glance: Double = 0) -> Pose {
        var pose = idle
        pose.sheet = true
        pose.turn = degrees / 180
        pose.glance = glance
        return pose
      }
      // Estimated separately from the slim drawing. The heads face about
      // 49 and 54 degrees towards the viewer, measured from profile.
      let quarter = dog ? standing(35, glance: 0.44) : standing(31, glance: 0.60)
      for (view, actor) in [
        ("quarter", quarter), ("idle", idle), ("front", standing(90)),
        ("side", standing(0)), ("back", standing(-90)),
      ] {
        let image = render([actor], scale: scale, columns: 1, painter: painter, transparent: true)
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
          throw CocoaError(.fileWriteUnknown)
        }
        pictures[name + "-" + view] = dataURL(png)
      }
    }
    let template = try String(contentsOfFile: "Tools/Comparison.html", encoding: .utf8)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let json = try encoder.encode(pictures)
    let report = template.replacingOccurrences(
      of: "/*IMAGES*/", with: String(decoding: json, as: UTF8.self))
    let file = folder.appendingPathComponent("index.html")
    try report.write(to: file, atomically: true, encoding: .utf8)
    print("Open \(file.path)")
  }
}
