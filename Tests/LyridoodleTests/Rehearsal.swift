import Foundation
import Testing
import simd

@testable import Lyridoodle

@Test @MainActor func floorWithoutMouseEvents() {
  let inside: (CGFloat) -> Bool = { (29..<1699).contains($0) }
  #expect(Dock.edge(outside: -1, inside: 864, contains: inside) == 29)
  #expect(Dock.edge(outside: 1728, inside: 864, contains: inside) == 1698)
}

@Test func fitAndOrder() {
  for w in [400.0, 530, 800, 1200, 1670, 2000] {
    let score = Score(width: w)
    #expect(
      score.lines.map(\.text).joined(separator: " ")
        == Phrase.demo.flatMap(\.words).joined(separator: " "))
    for line in score.lines {
      #expect(line.x >= score.home)
      #expect(line.right <= w - Score.margin)
      for word in line.words {
        #expect(abs(line.tip(at: word.start) - word.left) < 0.001)
        #expect(abs(line.tip(at: word.end - 0.000001) - word.right) < 0.01)
      }
    }
  }
}

@Test func handoff() {
  let score = Score(width: 1670)
  for line in score.lines {
    let current = score.cue(at: line.end - 0.0001)
    let next = score.cue(at: line.finish + 0.0001)
    if line.gap == 0 {
      #expect(current.artist != next.artist)
      #expect(abs(next.tip - score.home) < 0.1)
      let waiting = Pose.partner(current, score: score, clock: line.end)
      let writing = Pose.writer(next, clock: line.end)
      #expect(abs(waiting.center - writing.center) < 0.1)
      #expect(waiting.writing == 1)
    } else {
      #expect(current.artist == next.artist)
      #expect(next.tip > current.tip)
    }
  }
}

@Test func contact() {
  let score = Score(width: 1670)
  for t in stride(from: 0.0, to: score.duration * 2, by: 0.033) {
    let c = score.cue(at: t)
    let pose = Pose.writer(c, clock: t)
    let bones = pose.bones()
    let top = bones.flatMap { [$0.start, $0.end] }.max { $0.y + $0.w < $1.y + $1.w }!
    #expect(abs(Double(top.y + top.w) - 40) < 0.2)
    #expect(abs(pose.center + Double(top.x) - c.tip) < 0.1)
  }
}

@Test func magnifiedPaws() {
  let ridge = Ridge(x: 500, height: 14, tile: 38)
  #expect(ridge.rise(at: 500) == 14)
  #expect(ridge.rise(at: 550) >= 13)
  #expect(ridge.rise(at: 580) >= 9)
  #expect(ridge.rise(at: 620) <= 5)
  #expect(ridge.rise(at: 670) == 0)
  let score = Score(width: 1670)
  for t in stride(from: 0.0, to: 21.0, by: 0.08) {
    let cue = score.cue(at: t)
    var pose = Pose.writer(cue, clock: t)
    pose.ridge = ridge
    for index in [2, 5, 8, 11] {
      let toe = pose.bones()[index].start
      let ground = ridge.rise(at: pose.center + Double(toe.x))
      let y = ridge.rise(at: pose.center) + Double(toe.y - toe.w)
      #expect(y >= ground - 0.6)
      #expect(y <= ground + 4.5)
    }
  }
}

@Test func pinnedWhileListening() {
  let score = Score(width: 1670)
  for sample in [1.45, 2.84, 11.31, 13.43] {
    let cue = score.cue(at: sample)
    for t in stride(from: 0.0, to: 4.01, by: 0.04) {
      var actor = Pose.writer(cue, clock: sample)
      actor.react(.paused(t), lead: true, width: 1670)
      let bones = actor.bones()
      let point = bones[actor.artist == .pencil ? 15 : 22].end
      #expect(abs(Double(point.y + point.w) - 40) < 0.001)
      #expect(abs(Double(point.x) + actor.center - cue.tip) < 0.001)
      #expect(bones.allSatisfy { max($0.start.y + $0.start.w, $0.end.y + $0.end.w) <= 40.01 })
    }
  }
}

@Test func goodbye() {
  for artist: Artist in [.pencil, .brush] {
    for x in [100.0, 790.0, 1422.0] {
      let original = Pose(artist: artist, center: x, clock: 1.61, travel: 10)
      var actor = original
      actor.react(.stopped(1.9), lead: true, width: 1670)
      #expect(actor.still == 1 && actor.blink == 0 && actor.stride == 0)
      actor = original
      actor.react(.stopped(Interlude.exitTime), lead: true, width: 1670)
      #expect(actor.opacity == 0)
      #expect(x < 835 ? actor.center < -50 : actor.center > 1720)
    }
  }
}

@Test func curatedLooks() {
  let track = Recording(title: "Rain in my pocket", artist: "Biscuit", duration: 152, genre: "Jazz")
  #expect(Style().forSong(track).family == "Novel")
  #expect(Style.typeface(for: "Indie Folk") == "Journal")
  #expect(Style.typeface(for: "Punk Rock") == "Poster")
  #expect(Style.typeface(for: "") == "Rounded")
  #expect(Style.typeface(for: "Electronic") == "Classic")
  #expect(!Lookup.search(track).absoluteString.contains("Jazz"))
  #expect(track.queries.allSatisfy { $0.genre.isEmpty })
  for name in Style.fonts.dropFirst() {
    for size in Style.sizes {
      let chosen = Style(family: name, size: size, ink: Style.colors[4].1, automatic: false)
      let look = chosen.forSong(track)
      #expect(look.family == name && look.ink == chosen.ink)
      for width in [400.0, 830, 1670] {
        let score = Score(width: width, style: look)
        #expect(score.lines.allSatisfy { $0.right <= width - Score.margin })
      }
    }
  }
}

@Test func facesBelongToTheSkull() {
  let score = Score(width: 1670)
  for artist: Artist in [.pencil, .brush] {
    for turn in stride(from: 0.0, through: 1, by: 0.05) {
      var pose = Pose(artist: artist, center: 0, clock: 1, travel: 0, writing: 0, turn: turn)
      for rest in [0.0, 1] {
        pose.still = rest
        let face = Face(pose, pose.bones())
        // Square axes with the crown up, so a smile cannot slide onto a cheek.
        #expect(abs(simd_dot(face.forward, face.up)) < 0.001)
        #expect(abs(simd_dot(face.forward, face.side)) < 0.001)
        #expect(face.up.y > 0.4)
        // In profile he still looks a little towards us, whichever way he walks.
        let toUs = F4(sin(pose.yaw), 0, cos(pose.yaw), 0)
        #expect(simd_dot(face.forward, toUs) > 0.2)
        // The ears mirror each other across the nose.
        #expect(abs(face.ears.0.z + face.ears.2.z) < 0.01)
      }
    }
  }
  // Her brush stays the highest point, and his nose is the pencil lead.
  for t in stride(from: 0.0, to: score.duration, by: 0.07) {
    let cue = score.cue(at: t)
    let pose = Pose.writer(cue, clock: t)
    let bones = pose.bones()
    let tool = bones[pose.artist == .pencil ? 15 : 22].end
    for ear in bones[23...24] {
      #expect(max(ear.start.y + ear.start.w, ear.end.y + ear.end.w) < tool.y + tool.w - 0.5)
    }
  }
}
