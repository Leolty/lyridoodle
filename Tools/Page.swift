import AppKit
import IOSurface
import Metal

/// Render the real overlay offscreen. The website has no access to Music.
@MainActor enum Page {
  static func render() throws {
    let folder = URL(fileURLWithPath: "build/page")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let dock = Dock(
      screen: NSScreen.main!, rect: CGRect(x: 0, y: 0, width: 550, height: 52), window: 0,
      magnification: 0, tile: 48)
    let stage = try Stage(
      dock, style: Style(family: "Rounded"), phrases: Array(Phrase.demo.prefix(2)))
    let duration = stage.score.duration
    precondition(stage.score.passes == 2)
    for sleep in [false, true] {
      let total = sleep ? 58 : Int((duration * 25).rounded())
      for index in 0..<total {
        try autoreleasepool {
          let age = Double(index) / 25
          let clock = sleep ? 2.43 : duration * (1 + Double(index) / Double(total))
          stage.draw(
            clock, pointer: CGPoint(x: 0, y: 500), state: sleep ? .stopped(0.91 + age) : .playing)
          let filename = String(format: sleep ? "nap%03d.png" : "demo%03d.png", index)
          try save(stage, to: folder.appendingPathComponent(filename))
        }
      }
    }

    try samples(in: folder)
  }

  static func samples(in folder: URL) throws {
    let screen = NSScreen.main!
    let dock = Dock(
      screen: screen, rect: CGRect(x: 0, y: 0, width: 502, height: 48), window: 0, magnification: 0,
      tile: 42)
    let painter = try Painter(scale: Int(screen.backingScaleFactor))
    for (i, track) in Sampler.tracks.enumerated() {
      let style = Style().forSong(track)
      let stage = try Stage(
        dock, style: style, phrases: Sampler.phrases(for: style.font), renderer: painter,
        centered: true)
      let time = stage.score.lines[i % 2].start + 1.44
      stage.draw(time, pointer: CGPoint(x: 0, y: 500))
      try save(stage, to: folder.appendingPathComponent(track.genre.lowercased() + ".png"))
    }
  }

  private static func save(_ stage: Stage, to url: URL) throws {
    let scale = stage.painter.scale
    let done = stage.painter.queue.makeCommandBuffer()!
    done.commit()
    done.waitUntilCompleted()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for actor in [stage.lead, stage.other] {
      if let tile = actor.contents as? IOSurface { actor.contents = Portraits.read(tile) }
    }
    let ctx = CGContext(
      data: nil, width: Int(stage.dock.rect.width) * scale, height: 94 * scale, bitsPerComponent: 8,
      bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    stage.root.render(in: ctx)
    CATransaction.commit()
    try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
      .write(to: url)
  }
}
