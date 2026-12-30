import Testing
import simd

@testable import Lyridoodle

private func writer(_ time: Double) -> (Pose, Puppet) {
  let score = Score(width: 1670)
  let pose = Pose.writer(score.cue(at: time), clock: time)
  return (pose, Puppet(pose))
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
        // Even walking away from us, he shows both sides of his face.
        let toUs = F4(sin(pose.yaw), 0, cos(pose.yaw), 0)
        #expect(simd_dot(face.forward, toUs) > 0.2)
        #expect(abs(face.ears.0.root.z + face.ears.1.root.z) < 0.01)
      }
    }
  }
}

@Test func toolsStayHighest() {
  for t in stride(from: 0.0, to: Score(width: 1670).duration, by: 0.07) {
    let (pose, puppet) = writer(t)
    let bones = puppet.bones
    let tool = bones[pose.artist == .pencil ? 15 : 22].end
    for ear in bones[23...24] {
      #expect(max(ear.start.y + ear.start.w, ear.end.y + ear.end.w) < tool.y + tool.w - 0.5)
    }
  }
}

/// The rubber and her nose are the tools on the way back.
@Test func erasersReachTheInk() {
  for clock in stride(from: 0.0, to: 7.0, by: 0.31) {
    let dog = Pose(
      artist: .pencil, center: 0, clock: clock, travel: 30 * clock, writing: 0, turn: 1, erase: 1)
    let rubber = dog.bones()[22].end
    #expect(abs(Double(dog.across(rubber)) - dog.eraser) < 0.1)
    #expect(abs(rubber.y + rubber.w - 40) < 0.1)
    let fox = Pose(
      artist: .brush, center: 0, clock: clock, travel: 30 * clock, writing: 0, erase: 1)
    let nose = fox.bones()[15].end
    #expect(abs(Double(fox.across(nose)) - fox.eraser) < 0.1)
    #expect(abs(nose.y + nose.w - 40) < 0.1)
  }
}

/// Everything fits its tile, in every pose, so nothing is ever cut off.
@Test func nothingLeavesTheTile() {
  for artist: Artist in [.pencil, .brush] {
    for turn in stride(from: 0.0, through: 1, by: 0.1) {
      for (still, hold) in [(0.0, 0.0), (0, 1), (0.5, 0), (1, 0)] {
        for clock in stride(from: 0.0, to: 6, by: 0.7) {
          var pose = Pose(
            artist: artist, center: 0, clock: clock, travel: 40 * clock, turn: turn, stretch: hold)
          pose.still = still
          pose.attention = 1 - still
          for joint in Puppet(pose).bones.flatMap({ [$0.start, $0.end] }) {
            let x = pose.across(joint)
            #expect(abs(x) + joint.w < Float(Painter.width) / 2)
            #expect(joint.y + joint.w < Float(Painter.height) - Float(Painter.baseline))
          }
        }
      }
    }
  }
}

/// Lids meet in sleep and part when awake. A sleeper lies on the floor.
@Test func sleep() {
  for artist: Artist in [.pencil, .brush] {
    var pose = Pose(artist: artist, center: 0, clock: 1, travel: 0, writing: 0, stride: 0)
    #expect(Puppet(pose).face.lids.x - Puppet(pose).face.lids.y > 2)
    pose.still = 1
    let puppet = Puppet(pose)
    #expect(puppet.face.lids.x <= puppet.face.lids.y)
    #expect(puppet.bones[12].start.y - puppet.bones[12].start.w < 1.6)
  }
}

@Test func continuityAtHandoffs() {
  // Approach the same instant through both layer assignments. Every joint
  // should land in the same place, including the tips of the toes and ears.
  for width in [502.0, 1670] {
    let score = Score(width: width)
    for line in score.lines where line.gap == 0 {
      let a = line.finish - 0.000001
      let b = line.finish + 0.000001
      let before = score.cue(at: a)
      let after = score.cue(at: b)
      let pairs = [
        (Pose.relay(before, score: score, clock: a), Pose.writer(after, clock: b)),
        (Pose.writer(before, clock: a), Pose.relay(after, score: score, clock: b)),
      ]
      for (old, new) in pairs {
        #expect(old.artist == new.artist)
        let shift = F4(Float(old.center - new.center), 0, 0, 0)
        let movement = zip(old.bones(), new.bones()).map {
          max(simd_length($0.start + shift - $1.start), simd_length($0.end + shift - $1.end))
        }.max()!
        #expect(movement < 0.05)
      }
    }
  }
}

@Test func foxBalancesWhileWiping() {
  // Sweep a full stride, including the instant when the hind paws trade weight.
  for i in 0..<100 {
    var pose = Pose(
      artist: .brush, center: 0, clock: Double(i) / 25,
      travel: Pose.cycle(.brush) * Double(i) / 100, writing: 0, erase: 1)
    func heights(_ actor: Pose) -> [Float] {
      let rig = Puppet(actor)
      return [2, 5, 8, 11].map { index in
        let pad = rig.bones[index].start
        return pad.y - pad.w - actor.floor(rig.pivot)
      }
    }
    let wipe = heights(pose)
    #expect(abs(min(wipe[0], wipe[1])) < 0.001)
    #expect(min(wipe[2], wipe[3]) > 3)
    // Transition from walking forward to backing up without skipping a step.
    pose.erase = 0.19999
    let before = heights(pose)
    pose.erase = 0.20001
    for (a, b) in zip(before, heights(pose)) {
      #expect(abs(a - b) < 0.01)
    }
  }
}
