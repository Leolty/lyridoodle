import IOSurface
import Metal
import QuartzCore
import Testing
import simd

@testable import Lyridoodle

nonisolated(unsafe) private let plan = Plan(Score(width: 1670, sheet: Rehearsal.sheet), width: 1670)
private func singers(every step: Double) -> [(Double, Pose)] {
  plan.score.lines.flatMap { line in
    stride(from: line.start, to: line.end, by: step).map {
      ($0, plan.pose(plan.score.artist(line.pass), $0))
    }
  }
}
/// The end of the pencil, and the point of the brush.
private func tool(_ pose: Pose) -> F4 { pose.bones()[pose.artist == .pencil ? 15 : 22].end }

@Test func theToolIsOnTheWord() {
  for (t, pose) in singers(every: 0.05) {
    let tip = tool(pose)
    #expect(abs(tip.y + tip.w - 40) < 0.1)
    #expect(abs(pose.center + Double(pose.across(tip)) - plan.score.cue(at: t).tip) < 0.1)
    // Nothing is higher, so nobody covers the word they are writing.
    let puppet = Puppet(pose)
    for ear in puppet.bones[23...24] {
      #expect(max(ear.start.y + ear.start.w, ear.end.y + ear.end.w) < tip.y + tip.w - 0.5)
    }
  }
}

@Test func theRubberIsOnTheInk() {
  for clock in stride(from: 0.0, to: 7.0, by: 0.13) {
    for artist in [Artist.pencil, .brush] {
      let pose = Pose(
        artist: artist, center: 0, clock: clock, travel: 30 * clock, writing: artist == .brush ? 1 : 0,
        turn: 1, erase: 1)
      let end = pose.bones()[22].end
      #expect(abs(end.y + end.w - 40) < 0.1)
      // She flicks. He presses.
      #expect(abs(Double(pose.across(end)) - pose.eraser) < (artist == .pencil ? 0.1 : 3))
    }
  }
}

@Test func facesBelongToTheSkull() {
  for artist: Artist in [.pencil, .brush] {
    for turn in stride(from: 0.0, through: 1, by: 0.05) {
      var pose = Pose(artist: artist, center: 0, clock: 1, travel: 0, writing: 0, turn: turn)
      for rest in [0.0, 1] {
        pose.still = rest
        let face = Puppet(pose).face
        // Square axes with the crown up, so a smile cannot slide onto a cheek.
        #expect(abs(simd_dot(face.forward, face.up)) < 0.001)
        #expect(abs(simd_dot(face.forward, face.side)) < 0.001)
        #expect(face.up.y > 0.4)
        // Even walking away from us, both sides of the face show.
        #expect(simd_dot(face.forward, F4(sin(pose.yaw), 0, cos(pose.yaw), 0)) > 0.2)
        #expect(abs(face.ears.0.root.z + face.ears.1.root.z) < 0.01)
      }
    }
  }
}

/// Everything fits its tile, in every pose, so nothing is ever cut off.
@Test func nothingLeavesTheTile() {
  for artist: Artist in [.pencil, .brush] {
    for turn in stride(from: 0.0, through: 1, by: 0.1) {
      for (still, hold, erase) in [(0.0, 0.0, 0.0), (0, 1, 0), (0.5, 0, 0), (1, 0, 0), (0, 0, 1)] {
        for clock in stride(from: 0.0, to: 6, by: 0.7) {
          var pose = Pose(
            artist: artist, center: 0, clock: clock, travel: 40 * clock, turn: turn, erase: erase,
            stretch: hold)
          pose.still = still
          pose.attention = 1 - still
          for joint in Puppet(pose).bones.flatMap({ [$0.start, $0.end] }) {
            #expect(abs(pose.across(joint)) + joint.w < Float(Painter.width) / 2)
            #expect(joint.y + joint.w < Float(Painter.height) - Float(Painter.baseline))
          }
        }
      }
    }
  }
}

@Test func asleep() {
  for artist: Artist in [.pencil, .brush] {
    var pose = Pose(artist: artist, center: 0, clock: 1, travel: 0, writing: 0, stride: 0)
    #expect(Puppet(pose).face.lids.x - Puppet(pose).face.lids.y > 2)
    pose.still = 1
    let puppet = Puppet(pose)
    #expect(puppet.face.lids.x <= puppet.face.lids.y)
    #expect(puppet.bones[12].start.y - puppet.bones[12].start.w < 1.6)
  }
}

@Test func magnifiedPaws() {
  let ridge = Ridge(x: 500, height: 14, tile: 38)
  #expect(ridge.rise(at: 500) == 14 && ridge.rise(at: 550) >= 13)
  #expect(ridge.rise(at: 620) <= 5 && ridge.rise(at: 670) == 0)
  for (_, singer) in singers(every: 0.08) {
    var pose = singer
    pose.ridge = ridge
    let puppet = Puppet(pose)
    for index in [2, 5, 8, 11] {
      let toe = puppet.bones[index].start
      let ground = ridge.rise(at: pose.center + Double(pose.across(toe)))
      let y = ridge.rise(at: pose.center) + Double(toe.y - toe.w - pose.floor(puppet.pivot))
      #expect(y >= ground - 0.6 && y <= ground + 4.5)
    }
  }
}

@Test func pausedInTheMiddleOfAWord() {
  for (t, singer) in singers(every: 2.3) {
    for age in stride(from: 0.0, to: 4, by: 0.08) {
      var pose = singer
      pose.react(.paused(age), lead: true, width: 1670)
      let tip = tool(pose)
      #expect(abs(Double(tip.y + tip.w) - 40) < 0.001)
      #expect(abs(pose.center + Double(pose.across(tip)) - plan.score.cue(at: t).tip) < 0.1)
    }
  }
}

@Test func goodbye() {
  for artist: Artist in [.pencil, .brush] {
    for x in [100.0, 790.0, 1422.0] {
      var pose = Pose(artist: artist, center: x, clock: 1.61, travel: 10)
      pose.react(.stopped(1.9), lead: true, width: 1670)
      #expect(pose.still == 1 && pose.blink == 0 && pose.stride == 0)
      pose = Pose(artist: artist, center: x, clock: 1.61, travel: 10)
      pose.react(.stopped(Interlude.exitTime), lead: true, width: 1670)
      #expect(pose.opacity == 0)
      #expect(x < 835 ? pose.center < -50 : pose.center > 1720)
    }
  }
}

/// A tilted rubber can be right on paper while only one corner touches the
/// ink. So look at the picture, too.
@Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
@MainActor func visibleContact() throws {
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
      let ink = (0..<surface.width).filter { bytes[y * surface.bytesPerRow + $0 * 4 + 3] >= 128 }
      guard !ink.isEmpty else { continue }
      let middle = (Double(ink.reduce(0, +)) / Double(ink.count) + 0.5) / Double(scale)
      #expect(abs(Double(y) / Double(scale) - expected) <= 0.15)
      #expect(abs(middle - Double(Painter.width) / 2 - target) < 0.3)
      return
    }
    Issue.record("The renderer returned an empty tile")
  }
  for (t, pose) in singers(every: 3.1) {
    try check(pose, target: plan.score.cue(at: t).tip - pose.center)
  }
  let rubbing = Pose(artist: .pencil, center: 0, clock: 1, travel: 38, writing: 0, turn: 1, erase: 1)
  try check(rubbing, target: rubbing.eraser)
}
