import AppKit

/// Reads what the Music app is playing. It never opens Music, never presses
/// play, and changes nothing.
@MainActor final class Music {
  enum State: Sendable {
    /// Music is closed or stopped.
    case stopped
    /// `at` is when the position was true, on the clock of `CACurrentMediaTime`.
    case track(Recording, position: Double, playing: Bool, at: Double)
    /// macOS does not let us ask.
    case denied
  }
  private static let app = "com.apple.Music"
  private let desk = Desk()
  private let artwork = Artwork()
  private var poll: Timer?
  private var asking = false, again = false
  private var misses = 0
  private(set) var enabled = false
  var update: ((State) -> Void)?

  init() {
    for name in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
    ] {
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(changed), name: name, object: nil)
    }
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(changed), name: Notification.Name("com.apple.Music.playerInfo"),
      object: nil)
  }
  @objc private func changed(_ note: Notification) {
    if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
      app.bundleIdentifier != Self.app
    {
      return
    }
    if enabled { sample() }
  }
  func setEnabled(_ value: Bool) {
    enabled = value
    poll?.invalidate()
    misses = 0
    if value { sample() }
  }

  @objc func sample() {
    poll?.invalidate()
    guard enabled else { return }
    guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.app).isEmpty else {
      update?(.stopped)
      return
    }
    if asking {
      again = true
      return
    }
    asking = true
    Task {
      let answer = await desk.ask()
      asking = false
      guard enabled else { return }
      if again {
        again = false
        sample()
        return
      }
      receive(answer)
    }
  }
  private func receive(_ answer: Desk.Answer) {
    switch answer {
    case .state(let state):
      misses = 0
      update?(state)
      if case .track(_, _, let playing, _) = state, playing { schedule(1.5) } else { schedule(4) }
    case .denied:
      update?(.denied)
      schedule(5)
    case .failed:
      // Between two albums or streams, there is no current track for a moment.
      misses += 1
      if misses == 2 { update?(.stopped) }
      schedule(misses < 3 ? 0.45 : 4)
    }
  }
  private func schedule(_ delay: Double) {
    poll?.invalidate()
    guard enabled else { return }
    let timer = Timer(
      timeInterval: delay, target: self, selector: #selector(sample), userInfo: nil, repeats: false)
    timer.tolerance = delay > 2 ? 0.5 : 0.1
    RunLoop.main.add(timer, forMode: .common)
    poll = timer
  }

  /// The cover of the current song, from the Music app on this Mac.
  func cover(of track: Recording) async -> Data? {
    guard enabled else { return nil }
    return await artwork.get(for: track)
  }
}

/// Apple events wait for an answer, which can take a while when Music is busy.
/// They wait here, on a queue of their own, and the animation goes on.
private final class Desk: @unchecked Sendable {
  enum Answer: Sendable {
    case state(Music.State)
    case denied, failed
  }
  private let queue = DispatchQueue(label: "com.leoii22.Lyridoodle.music", qos: .userInitiated)
  private var script: NSAppleScript?

  private static let question = """
    if application id "com.apple.Music" is not running then return {0}
    with timeout of 2 seconds
      tell application id "com.apple.Music"
        set activeState to player state
        if activeState is stopped then return {0}
        set theSong to current track
        set theGenre to ""
        try
          set theGenre to genre of theSong
          if theGenre is missing value then set theGenre to ""
        end try
        return {name of theSong, artist of theSong, duration of theSong, theGenre, activeState is not paused, player position}
      end tell
    end timeout
    """

  func ask() async -> Answer {
    await withCheckedContinuation { done in
      queue.async { done.resume(returning: self.read()) }
    }
  }
  private func read() -> Answer {
    if script == nil {
      script = NSAppleScript(source: Self.question)
      script?.compileAndReturnError(nil)
    }
    var error: NSDictionary?
    guard let reply = script?.executeAndReturnError(&error), error == nil else {
      let code = error?[NSAppleScript.errorNumber] as? Int
      return code == -1743 || code == -1744 ? .denied : .failed
    }
    // The position is the last thing asked for.
    let now = CACurrentMediaTime()
    guard reply.numberOfItems == 6 else { return .state(.stopped) }
    guard let title = reply.atIndex(1)?.stringValue, !title.isEmpty,
      let length = reply.atIndex(3)?.doubleValue, length > 0,
      let position = reply.atIndex(6)?.doubleValue, position.isFinite
    else { return .state(.stopped) }
    let song = Recording(
      title: title, artist: reply.atIndex(2)?.stringValue ?? "", duration: length,
      genre: reply.atIndex(4)?.stringValue ?? "")
    return .state(
      .track(
        song, position: max(0, position), playing: reply.atIndex(5)?.booleanValue ?? false, at: now))
  }
}

// Use Music's scripting dictionary directly for the optional, slower artwork
// request. This leaves the serial AppleScript queue free to follow playback.
private actor Artwork {
  typealias Descriptor = NSAppleEventDescriptor

  func get(for track: Recording) -> Data? {
    guard !Task.isCancelled else { return nil }
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").first else { return nil }
    let target = Descriptor(processIdentifier: app.processIdentifier)
    func object(_ kind: OSType, _ form: OSType, _ key: Descriptor, in parent: Descriptor) -> Descriptor? {
      let spec = Descriptor.record()
      spec.setDescriptor(Descriptor(typeCode: kind), forKeyword: OSType(keyAEDesiredClass))
      spec.setDescriptor(Descriptor(enumCode: form), forKeyword: OSType(keyAEKeyForm))
      spec.setDescriptor(key, forKeyword: OSType(keyAEKeyData))
      spec.setDescriptor(parent, forKeyword: OSType(keyAEContainer))
      return spec.coerce(toDescriptorType: OSType(typeObjectSpecifier))
    }
    func read(_ property: OSType, of parent: Descriptor) -> Descriptor? {
      guard !Task.isCancelled, let ref = object(OSType(typeProperty), OSType(formPropertyID), Descriptor(typeCode: property), in: parent)
      else { return nil }
      let query = Descriptor(eventClass: OSType(kAECoreSuite), eventID: OSType(kAEGetData), targetDescriptor: target,
                             returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
      query.setParam(ref, forKeyword: OSType(keyDirectObject))
      let reply = try? query.sendEvent(options: [.waitForReply, .neverInteract], timeout: 2)
      return reply?.paramDescriptor(forKeyword: OSType(keyDirectObject))
    }
    // pTrk, pnam, pArt, cArt, pRaw. Retain Music's reference to this track
    // across all reads, even if the user skips ahead.
    guard let current = read(0x7054726b, of: .null()),
          read(0x706e616d, of: current)?.stringValue == track.title,
          read(0x70417274, of: current)?.stringValue ?? "" == track.artist,
          let art = object(0x63417274, OSType(formAbsolutePosition), Descriptor(int32: 1), in: current),
          let data = read(0x70526177, of: art)?.data,
          data.count > 100, data.count < 40_000_000
    else { return nil }
    return data
  }
}
