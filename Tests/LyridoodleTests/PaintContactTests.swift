import IOSurface
import Metal
import QuartzCore
import Testing

@testable import Lyridoodle

/// A tilted eraser can be mathematically on target while just one corner
/// of the rubber touches the ink. Check the visible surface as well as joints.
@Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
@MainActor func renderedContact() throws {
  let scale = 8
  let painter = try Painter(scale: scale)
  let layer = CALayer()
  func check(_ pose: Pose, target: Double) throws {
    painter.render([(pose, layer)])
    let fence = try #require(painter.queue.makeCommandBuffer())
    fence.commit()
    fence.waitUntilCompleted()
    let surface = try #require(layer.contents as? IOSurface)
    surface.lock(options: .readOnly, seed: nil)
    defer { surface.unlock(options: .readOnly, seed: nil) }
    let bytes = surface.baseAddress.assumingMemoryBound(to: UInt8.self)
    let expected = Double(Painter.height) - Painter.baseline - 40
    for y in 0..<surface.height {
      var sum = 0
      var count = 0
      for x in 0..<surface.width where bytes[y * surface.bytesPerRow + x * 4 + 3] >= 128 {
        sum += x
        count += 1
      }
      if count > 0 {
        let top = Double(y) / Double(scale)
        let mid = (Double(sum) / Double(count) + 0.5) / Double(scale)
        let center = mid - Double(Painter.width) / 2
        #expect(abs(top - expected) <= 0.125)
        #expect(abs(center - target) < 0.23)
        return
      }
    }
    Issue.record("The renderer returned an empty tile")
  }
  let score = Score(width: 1670)
  for t in [0.48, 1.38, 2.91, 10.92, 11.47, 13.49] {
    let cue = score.cue(at: t)
    var actor = Pose.writer(cue, clock: t)
    try check(actor, target: cue.tip - actor.center)
    actor.react(.paused(1), lead: true, width: 1670)
    try check(actor, target: cue.tip - actor.center)
    var other = Pose(
      artist: cue.artist.partner, center: 0, clock: t, travel: t * 38, writing: 0, erase: 1)
    other.turn = other.artist == .pencil ? 1 : 0
    try check(other, target: other.eraser)
  }
}
