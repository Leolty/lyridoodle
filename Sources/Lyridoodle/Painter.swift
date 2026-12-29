import IOSurface
import Metal
import QuartzCore

/// Only the two small character tiles are redrawn. The lyric layers stay cached.
final class Painter {
  static let width = 112, height = 58, baseline = 9.0
  let device: MTLDevice, queue: MTLCommandQueue, pipeline: MTLRenderPipelineState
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
    let p = MTLRenderPipelineDescriptor()
    p.vertexFunction = lib.makeFunction(name: "tileVertex")
    p.fragmentFunction = lib.makeFunction(name: "draw")
    p.colorAttachments[0].pixelFormat = .bgra8Unorm
    pipeline = try d.makeRenderPipelineState(descriptor: p)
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
      enc.setRenderPipelineState(pipeline)
      let bones = pose.bones()
      var info = F4(
        Float(bones.count), Float(scale), Float(Self.width) / 2,
        Float(Self.height) - Float(Self.baseline))
      enc.setFragmentBytes(&info, length: MemoryLayout<F4>.stride, index: 0)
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

  static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Bone { float4 a, b, color; };
    vertex float4 tileVertex(uint i [[vertex_id]]) {
        return float4(i==1 ? 3 : -1, i==2 ? 3 : -1, 0, 1);
    }
    // Intersect an orthographic ray with each tapered capsule. The highest
    // point of the swept spheres is either an endpoint or a tangent.
    fragment float4 draw(float4 pixel [[position]],constant float4& info [[buffer(0)]],
                         constant Bone* bones [[buffer(1)]]) {
        float2 p = float2(pixel.x / info.y - info.z, info.w - pixel.y / info.y);
        float depth = -1000, dist = 10;
        float3 n = 0, color = 0;
        for(int i=0;i<int(info.x);++i) {
            float4 a = bones[i].a, b = bones[i].b;
            float2 q = p-a.xy;
            float4 d = b-a;
            if(any(abs(q-d.xy*0.5)>abs(d.xy)*0.5+max(a.w,b.w)+1.6)) continue;
            float k = dot(d.xy,d.xy)-d.w*d.w;
            float l = dot(q,d.xy)+a.w*d.w;
            float h = a.w*a.w-dot(q,q);
            float mid = k>0.0001 ? l/k : 0;
            float t = k>0.0001 ? saturate(mid) : float(2*l>k);
            float4 center = a+t*d;
            float2 r = p-center.xy;
            float delta = length(r)-center.w;
            dist = min(dist,delta);
            if(delta>0) continue;
            if(k>0.0001 && d.z!=0) {
                t = saturate(mid+d.z*sqrt(max(0.0f,(h+l*mid)/(k*(k+d.z*d.z)))));
                center = a+t*d;
                r = p-center.xy;
            }
            float z = sqrt(max(0.0f,center.w*center.w-dot(r,r)));
            if(center.z+z > depth) {
                depth = center.z+z;
                n = float3(r,z)/center.w;
                color = bones[i].color.xyz;
            }
        }
        float alpha = 1.0-smoothstep(0.68,1.36,dist);
        float3 border = float3(0.20,0.075,0.052);
        float light = dot(n,normalize(float3(-0.36,0.68,0.81)));
        float3 coat = color*(0.79+0.22*light) + 0.10*pow(saturate(light),12.0);
        float3 ink = mix(border,coat,1.0-smoothstep(-0.45,0.0,dist));
        return float4(ink*alpha,alpha);
    }
    """
}
