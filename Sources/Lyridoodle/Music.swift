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
  func localFile(for track: Recording) -> URL? {
    guard enabled else { return nil }
    let script = NSAppleScript(
      source: """
        if application id "com.apple.Music" is not running then return {}
        with timeout of 1 second
          tell application id "com.apple.Music"
            set songItem to current track
            if class of songItem is not file track then return {}
            return {name of songItem, artist of songItem, POSIX path of (get location of songItem)}
          end tell
        end timeout
        """)
    guard let reply = script?.executeAndReturnError(nil), reply.numberOfItems == 3,
      reply.atIndex(1)?.stringValue == track.title, reply.atIndex(2)?.stringValue == track.artist,
      let path = reply.atIndex(3)?.stringValue, path.hasPrefix("/")
    else { return nil }
    return URL(fileURLWithPath: path)
  }
  private var poll: Timer?
  private var misses = 0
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
    misses = 0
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
      let code = error?[NSAppleScript.errorNumber] as? Int
      if code == -1743 || code == -1744 {
        update?(.unavailable)
        return
      }
      // Music briefly has no current track when it crosses an album or
      // stream boundary. Give it another sample before clearing the stage.
      misses += 1
      if misses == 2 { update?(.stopped) }
      schedule(misses < 3 ? 0.45 : 4)
      return
    }
    misses = 0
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
      delay = playing ? 0.92 : 4
    } else {
      update?(.stopped)
    }
    schedule(delay)
  }
  private func schedule(_ delay: Double) {
    poll?.invalidate()
    guard enabled else { return }
    poll = Timer.scheduledTimer(
      timeInterval: delay, target: self, selector: #selector(sample), userInfo: nil, repeats: false)
  }
}
