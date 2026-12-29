import IOSurface
import Metal
import QuartzCore

/// Only the two small character tiles are redrawn. The lyric layers stay cached.
final class Painter {
  static let width = 112, height = 58, baseline = 9.0
  let device: MTLDevice, queue: MTLCommandQueue
  private let pipelines: [MTLRenderPipelineState]
  var paint = Style.rgb(Style().ink)
  let scale: Int
  struct Tile {
    let surface: IOSurface
    let texture: MTLTexture
  }
  private var tiles = [Tile]()
  private var cursor = 0

  init(scale: Int) throws {
    guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue()
    else { throw CocoaError(.featureUnsupported) }
    self.scale = scale
    device = d
    queue = q
    let lib = try d.makeLibrary(source: Self.shader, options: nil)
    pipelines = try [Artist.pencil, .brush].map { artist in
      var dog = artist == .pencil
      let values = MTLFunctionConstantValues()
      values.setConstantValue(&dog, type: .bool, index: 0)
      let p = MTLRenderPipelineDescriptor()
      p.vertexFunction = lib.makeFunction(name: "tileVertex")
      p.fragmentFunction = try lib.makeFunction(name: "draw", constantValues: values)
      p.colorAttachments[0].pixelFormat = .bgra8Unorm
      return try d.makeRenderPipelineState(descriptor: p)
    }
    let w = Self.width * scale
    let h = Self.height * scale
    let t = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    t.usage = .renderTarget
    t.storageMode = d.hasUnifiedMemory ? .shared : .managed
    for _ in 0..<8 {
      guard
        let surface = IOSurface(properties: [
          .width: w, .height: h, .bytesPerElement: 4, .pixelFormat: 0x4247_5241,
        ]),
        let texture = d.makeTexture(
          descriptor: t, iosurface: unsafeBitCast(surface, to: IOSurfaceRef.self), plane: 0)
      else { throw CocoaError(.featureUnsupported) }
      tiles.append(Tile(surface: surface, texture: texture))
    }
  }

  func render(_ actors: [(Pose, CALayer)]) {
    guard let cmd = queue.makeCommandBuffer() else { return }
    var pending = [(CALayer, Tile)]()
    for (pose, layer) in actors {
      guard
        let index = (1...tiles.count).map({ (cursor + $0) % tiles.count }).first(where: { i in
          !tiles[i].surface.isInUse
            && !pending.contains(where: { $0.1.surface === tiles[i].surface })
        })
      else { continue }
      cursor = index
      let tile = tiles[index]
      let pass = MTLRenderPassDescriptor()
      pass.colorAttachments[0].texture = tile.texture
      pass.colorAttachments[0].loadAction = .dontCare
      pass.colorAttachments[0].storeAction = .store
      guard let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { continue }
      enc.setRenderPipelineState(pipelines[pose.artist == .pencil ? 0 : 1])
      let bones = pose.bones()
      var info = F4(
        0, Float(scale), Float(Self.width) / 2,
        Float(Self.height) - Float(Self.baseline))
      enc.setFragmentBytes(&info, length: MemoryLayout<F4>.stride, index: 0)
      var face = F4(cos(pose.yaw), sin(pose.yaw), pose.blink, Float(pose.stretch))
      enc.setFragmentBytes(&face, length: MemoryLayout<F4>.stride, index: 2)
      var paint = self.paint
      paint.w = Float(pose.glance)
      enc.setFragmentBytes(&paint, length: MemoryLayout<F4>.stride, index: 3)
      var skull = Face(pose, bones)
      enc.setFragmentBytes(&skull, length: MemoryLayout<Face>.stride, index: 4)
      bones.withUnsafeBytes { bytes in
        enc.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 1)
      }
      enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
      enc.endEncoding()
      pending.append((layer, tile))
    }
    cmd.commit()
    cmd.waitUntilScheduled()
    for (layer, tile) in pending { layer.contents = tile.surface }
  }

}
