import IOSurface
import Metal
import QuartzCore

/// Only the two small character tiles are redrawn. The lyric layers stay cached.
final class Painter {
  static let width = 112, height = 58, baseline = 9.0
  let device: MTLDevice, queue: MTLCommandQueue, pipeline: MTLRenderPipelineState
  let strands: MTLRenderPipelineState, base: MTLTexture, groom: MTLTexture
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
    let lib = try d.makeLibrary(source: Self.shader + Self.fleece, options: nil)
    let p = MTLRenderPipelineDescriptor()
    p.vertexFunction = lib.makeFunction(name: "tileVertex")
    p.fragmentFunction = lib.makeFunction(name: "draw")
    p.colorAttachments[0].pixelFormat = .bgra8Unorm
    p.colorAttachments[1].pixelFormat = .rgba16Float
    pipeline = try d.makeRenderPipelineState(descriptor: p)
    let w = Self.width * scale
    let h = Self.height * scale
    let t = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    t.usage = [.renderTarget, .shaderRead]
    t.storageMode = .private
    guard let color = d.makeTexture(descriptor: t) else { throw CocoaError(.featureUnsupported) }
    base = color
    t.pixelFormat = .rgba16Float
    guard let surfaceData = d.makeTexture(descriptor: t) else {
      throw CocoaError(.featureUnsupported)
    }
    groom = surfaceData
    t.pixelFormat = .bgra8Unorm
    let fur = MTLRenderPipelineDescriptor()
    fur.vertexFunction = lib.makeFunction(name: "grow")
    fur.fragmentFunction = lib.makeFunction(name: "fiber")
    let output = fur.colorAttachments[0]!
    output.pixelFormat = t.pixelFormat
    output.isBlendingEnabled = true
    output.sourceRGBBlendFactor = .one
    output.sourceAlphaBlendFactor = .one
    output.destinationRGBBlendFactor = .oneMinusSourceAlpha
    output.destinationAlphaBlendFactor = .oneMinusSourceAlpha
    strands = try d.makeRenderPipelineState(descriptor: fur)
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
      pass.colorAttachments[0].texture = base
      pass.colorAttachments[1].texture = groom
      pass.colorAttachments[1].loadAction = .dontCare
      pass.colorAttachments[1].storeAction = .store
      pass.colorAttachments[0].loadAction = .dontCare
      pass.colorAttachments[0].storeAction = .store
      guard let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { continue }
      enc.setRenderPipelineState(pipeline)
      let bones = pose.bones()
      var info = F4(
        pose.artist == .pencil ? 1 : 0, Float(scale), Float(Self.width) / 2,
        Float(Self.height) - Float(Self.baseline))
      enc.setFragmentBytes(&info, length: MemoryLayout<F4>.stride, index: 0)
      var face = F4(cos(pose.yaw), sin(pose.yaw), pose.blink, Float(pose.stretch))
      enc.setFragmentBytes(&face, length: MemoryLayout<F4>.stride, index: 2)
      var paint = self.paint
      paint.w = Float(pose.glance)
      enc.setFragmentBytes(&paint, length: MemoryLayout<F4>.stride, index: 3)
      bones.withUnsafeBytes { bytes in
        enc.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 1)
      }
      enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
      enc.endEncoding()
      guard let copy = cmd.makeBlitCommandEncoder() else { continue }
      copy.copy(from: base, to: tile.texture)
      copy.endEncoding()
      let top = MTLRenderPassDescriptor()
      top.colorAttachments[0].texture = tile.texture
      top.colorAttachments[0].loadAction = .load
      top.colorAttachments[0].storeAction = .store
      guard let hair = cmd.makeRenderCommandEncoder(descriptor: top) else { continue }
      hair.setRenderPipelineState(strands)
      hair.setVertexBytes(&info, length: MemoryLayout<F4>.stride, index: 0)
      bones.withUnsafeBytes { hair.setVertexBytes($0.baseAddress!, length: $0.count, index: 1) }
      hair.setVertexBytes(&face, length: MemoryLayout<F4>.stride, index: 2)
      hair.setVertexTexture(base, index: 0)
      hair.setVertexTexture(groom, index: 1)
      hair.setFragmentTexture(groom, index: 0)
      hair.drawPrimitives(
        type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 12000 * max(2, scale))
      hair.endEncoding()
      pending.append((layer, tile))
    }
    cmd.commit()
    cmd.waitUntilScheduled()
    for (layer, tile) in pending { layer.contents = tile.surface }
  }

}
