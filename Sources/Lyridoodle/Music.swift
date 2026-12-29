import AppKit

/// A read-only bridge. Never launches Music, asks it to play, or loads artwork.
@MainActor final class Music {
  enum State {
    case stopped
    case track(Recording, position: Double, playing: Bool)
    case unavailable
  }
  private lazy var script = NSAppleScript(
    source: """
      if application id "com.apple.Music" is not running then return {0}
      with timeout of 2 seconds
        tell application id "com.apple.Music"
          set activeState to player state
          if activeState is stopped then return {0}
          set currentItemRef to current track
          set trackTitle to name of currentItemRef
          set trackArtist to artist of currentItemRef
          set totalSeconds to duration of currentItemRef
          set elapsedTime to player position
          set genreTag to ""
          try
            set genreTag to genre of currentItemRef
            if genreTag is missing value then set genreTag to ""
          end try
          return {1, trackTitle, trackArtist, totalSeconds, elapsedTime, activeState is playing, genreTag}
        end tell
      end timeout
      """)
  private var poll: Timer?
  var enabled = false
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
      app.bundleIdentifier != "com.apple.Music"
    {
      return
    }
    if enabled { sample() }
  }
  func setEnabled(_ value: Bool) {
    enabled = value
    poll?.invalidate()
    if value { sample() }
  }
  @objc func sample() {
    poll?.invalidate()
    guard enabled else { return }
    guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty
    else {
      update?(.stopped)
      return
    }
    var error: NSDictionary?
    guard let reply = script?.executeAndReturnError(&error), error == nil else {
      update?(.unavailable)
      return
    }
    var delay = 5.0
    if reply.numberOfItems >= 6, let title = reply.atIndex(2)?.stringValue,
      let artist = reply.atIndex(3)?.stringValue,
      let length = reply.atIndex(4)?.doubleValue, let pos = reply.atIndex(5)?.doubleValue,
      let playing = reply.atIndex(6)?.booleanValue, !title.isEmpty, !artist.isEmpty, length > 0,
      pos.isFinite
    {
      update?(
        .track(
          Recording(
            title: title, artist: artist, duration: length,
            genre: reply.atIndex(7)?.stringValue ?? ""), position: max(0, pos),
          playing: playing))
      delay = playing ? 1.25 : 4
    } else {
      update?(.stopped)
    }
    poll = Timer.scheduledTimer(
      timeInterval: delay, target: self, selector: #selector(sample), userInfo: nil, repeats: false)
  }
}
