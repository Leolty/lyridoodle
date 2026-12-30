import AppKit
import Metal
import QuartzCore

/// Takes pictures of the real stage, without a window and without a screen.
@MainActor final class Film {
  let size: CGSize, scale: Int
  private let device: MTLDevice, queue: MTLCommandQueue
  private let texture: MTLTexture, renderer: CARenderer
  let root = CALayer()

  init(_ size: CGSize, scale: Int = 2) throws {
    self.size = size
    self.scale = scale
    device = MTLCreateSystemDefaultDevice()!
    queue = device.makeCommandQueue()!
    let kind = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm, width: Int(size.width) * scale, height: Int(size.height) * scale,
      mipmapped: false)
    kind.usage = [.renderTarget, .shaderRead]
    kind.storageMode = .shared
    texture = device.makeTexture(descriptor: kind)!
    renderer = CARenderer(
      mtlTexture: texture,
      options: [
        kCARendererColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        kCARendererMetalCommandQueue: queue,
      ])
    // Core Animation measures in pixels here.
    let world = CALayer()
    world.anchorPoint = .zero
    world.bounds.size = CGSize(width: size.width * Double(scale), height: size.height * Double(scale))
    root.anchorPoint = .zero
    root.bounds.size = size
    root.setAffineTransform(CGAffineTransform(scaleX: Double(scale), y: Double(scale)))
    world.addSublayer(root)
    renderer.layer = world
    renderer.bounds = world.bounds
  }

  /// One frame, after everything that draws into it is done.
  func frame(_ stage: Stage?) -> CGImage {
    if let done = stage?.painter.queue.makeCommandBuffer() {
      done.commit()
      done.waitUntilCompleted()
    }
    CATransaction.flush()
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].clearColor = MTLClearColor()
    let clear = queue.makeCommandBuffer()!
    clear.makeRenderCommandEncoder(descriptor: pass)!.endEncoding()
    clear.commit()
    renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
    renderer.addUpdate(renderer.bounds)
    renderer.render()
    renderer.endFrame()
    let fence = queue.makeCommandBuffer()!
    fence.commit()
    fence.waitUntilCompleted()
    let row = texture.width * 4
    var bytes = Data(count: row * texture.height)
    // The first row of a layer is at the bottom.
    bytes.withUnsafeMutableBytes { all in
      for y in 0..<texture.height {
        texture.getBytes(
          all.baseAddress! + (texture.height - 1 - y) * row, bytesPerRow: row,
          from: MTLRegionMake2D(0, y, texture.width, 1), mipmapLevel: 0)
      }
    }
    return CGImage(
      width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: row, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: [
        .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
      ], provider: CGDataProvider(data: bytes as CFData)!, decode: nil, shouldInterpolate: true,
      intent: .defaultIntent)!
  }

  static func save(_ image: CGImage, _ path: String) throws {
    let url = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
  }
}
