import AppKit
import ScreenCaptureKit
import UniformTypeIdentifiers

@main
@MainActor
final class App: NSObject, NSApplicationDelegate {
  private var stage: Stage?
  private var timer: Timer?
  private var clock = Playback()
  private var pending: (sheet: Sheet, at: Double)?
  private var lookupBegan: Double?
  private var fps = 0.0
  private var lastPointer: CGPoint?
  private var paintEngine: Painter?
  private var preparing = true
  private var hidden = false
  private var item: NSStatusItem!
  private var toggle: NSMenuItem!
  private let trackItem = NSMenuItem()
  private let artistItem = NSMenuItem()
  private let info = NSMenuItem()
  private var fileItem: NSMenuItem!
  private var removeItem: NSMenuItem!
  private var cover: Pigment?
  private var artwork: Task<Void, Never>?
  private var extra: Bool { UserDefaults.standard.bool(forKey: "ExtraLyrics") }
  private var delay = UserDefaults.standard.integer(forKey: "DelayMS")
  private var offset: Double { following ? Double(delay) / 1000 : 0 }
  // Optional, bounded local diagnostics. Contains no titles, positions,
  // artwork, identifiers, source text or audio.
  private var checking = CommandLine.arguments.contains("--check-clock")
  private var checks = 0

  private func lyricTime(_ raw: Double) -> Double { max(0, raw - offset) }
  private var captureTimes: [Double] = []
  private var inspectActing = false
  private var directory: URL?
  private var nextCheck = 0.0
  private let music = Music()
  private var settings: Settings?
  private var style = Style.saved
  private var following = false
  private var song: Recording? {
    didSet {
      updateMenu()
      settings?.nowPlaying(song, cover: cover)
    }
  }
  private func updateMenu(pausedTrack: Recording? = nil) {
    let metadata = song ?? pausedTrack
    func title(_ value: String) -> String {
      value.count > 62 ? String(value.prefix(60)) + "…" : value
    }
    trackItem.title = metadata.map { title($0.title) } ?? "Lyridoodle"
    artistItem.title = metadata.map { title($0.artist) } ?? ""
    artistItem.isHidden = metadata == nil
    fileItem?.isHidden = song == nil
    removeItem?.isHidden = song.map { !Archive().imported($0) } ?? true
  }

  private func loadArtwork() {
    artwork?.cancel()
    cover = nil
    guard style.useArtwork, let track = song, let url = music.localFile(for: track) else { return }
    artwork = Task {
      guard let palette = await Pigment.embedded(in: url), !Task.isCancelled, song == track else {
        return
      }
      cover = palette
      settings?.nowPlaying(track, cover: palette)
      configure()
    }
  }
  private var sheet: Sheet?
  private var reading: Task<Void, Never>?
  private var refresh: Task<Void, Never>?
  private var paused: Double?
  private var stopped: Double?
  private var pauseBegan: Double?
  private var message = "Dock rehearsal" {
    didSet {
      settings?.status.stringValue = message
      info.title = message
    }
  }

  static func main() {
    let app = NSApplication.shared
    let delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Compile in parallel with the first song lookup. Until the renderer
    // is ready, Music can still pause, seek or switch to a different song.
    let warmup = Task.detached(priority: .userInitiated) { Painter.prepare() }
    let args = CommandLine.arguments
    if let i = args.firstIndex(of: "--inspect"), i + 1 < args.count {
      directory = URL(fileURLWithPath: args[i + 1])
      inspectActing = args.contains("--acting")
      captureTimes = [0.55, 2.3, 5.25, 9.92, 10.28, 10.95, 11.66, 12.65, 14.9, 20.7, 21.65]
      if inspectActing {
        captureTimes += [23.2, 24.11, 26.52, 27.96, 29.36, 30.12, 30.86, 32.85, 34.7]
      }
    }
    hidden = args.contains("--hidden")
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = MenuMark.image()
    let menu = NSMenu()
    for label in [trackItem, artistItem, info] {
      label.isEnabled = false
      menu.addItem(label)
    }
    info.title = message
    menu.addItem(.separator())
    toggle = menu.addItem(withTitle: "", action: #selector(switchDemo), keyEquivalent: "")
    toggle.target = self
    let sync = menu.addItem(
      withTitle: "Adjust Timing…", action: #selector(adjustTiming), keyEquivalent: "")
    sync.target = self
    fileItem = menu.addItem(
      withTitle: "Use Timed Lyrics File…", action: #selector(loadFile), keyEquivalent: "")
    fileItem.target = self
    removeItem = menu.addItem(
      withTitle: "Use Online Lyrics", action: #selector(forgetFile), keyEquivalent: "")
    removeItem.target = self
    updateMenu()
    menu.addItem(.separator())
    let appearance = menu.addItem(
      withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
    appearance.target = self
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "Quit Lyridoodle", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    item.menu = menu
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(reload),
      name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    clock.reset(at: CACurrentMediaTime())
    following = UserDefaults.standard.bool(forKey: "FollowMusic") && directory == nil
    music.update = { [weak self] state in self?.receive(state) }
    if following { music.setEnabled(!hidden) }
    Task {
      await warmup.value
      preparing = false
      if !following { clock.reset(at: CACurrentMediaTime()) }
      configure()
      showInspector()
    }
  }

  private func showInspector() {
    if let directory, #available(macOS 14.4, *) {
      let prefs = makeSettings()
      prefs.status.stringValue = message
      prefs.panel.orderBack(nil)
      Task {
        try? await Task.sleep(for: .milliseconds(350))
        await inspect(prefs.panel, url: directory.appendingPathComponent("settings.png"))
        if !prefs.panel.isKeyWindow { prefs.panel.orderOut(nil) }
      }
    }
  }

  private func makeSettings() -> Settings {
    if let settings { return settings }
    let prefs = Settings()
    prefs.onStyle = { [weak self] value in
      guard let self else { return }
      let changed = self.style.useArtwork != value.useArtwork
      self.style = value
      if changed { self.loadArtwork() }
      self.refresh?.cancel()
      self.refresh = Task {
        try? await Task.sleep(for: .milliseconds(150))
        if !Task.isCancelled { self.configure() }
      }
    }
    prefs.onTiming = { [weak self] in
      self?.delay = UserDefaults.standard.integer(forKey: "DelayMS")
      self?.configure()
    }
    prefs.onSource = { [weak self] in self?.restartLookup() }
    prefs.onMusic = { [weak self] value in
      guard let self else { return }
      self.cancelTrack()
      self.following = value
      self.hidden = false
      self.directory = nil
      UserDefaults.standard.set(value, forKey: "FollowMusic")
      self.clock.reset(at: CACurrentMediaTime())
      self.message = value ? "Waiting for Music" : "Dock rehearsal"
      // The initial Music sample may install a stage synchronously.
      let previous = self.stage
      self.music.setEnabled(value)
      if self.stage === previous { self.configure() }
    }
    settings = prefs
    return prefs
  }
  @objc private func showSettings() {
    makeSettings().show(following: following, message: message, recording: song, cover: cover)
  }
  @objc private func adjustTiming() {
    showSettings()
    settings?.focusTiming()
  }

  private func restartLookup() {
    guard following, !hidden, let track = song, stopped == nil else { return }
    reading?.cancel()
    Task {
      await Lookup.shared.forget(track)
      guard song == track else { return }
      cancelTrack()
      music.sample()
      if song == nil { configure() }
    }
  }
  @objc private func forgetFile() {
    guard let song else { return }
    do {
      try Archive().remove(song)
      restartLookup()
    } catch { NSApp.presentError(error) }
  }
  @objc private func loadFile() {
    guard let track = song else { return }
    let panel = NSOpenPanel()
    panel.message =
      "Choose timed lyrics for “" + track.title + "” by " + track.artist
      + ". A copy stays on this Mac."
    panel.allowedContentTypes = ["lrc", "ttml", "xml"].compactMap { UTType(filenameExtension: $0) }
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { [weak self] response in
      guard let self, response == .OK, let url = panel.url else { return }
      do {
        guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) < 2_000_000,
          let local = Archive.parse(
            try Data(contentsOf: url), duration: track.duration, source: "Local")
        else {
          let alert = NSAlert()
          alert.messageText = "No usable timing for this recording"
          alert.informativeText = "Choose a matching LRC or TTML file smaller than 2 MB."
          alert.runModal()
          return
        }
        try Archive().store(local, for: track, manual: true)
        guard self.song == track, self.stopped == nil else { return }
        self.reading?.cancel()
        self.install(local)
        self.updateMenu()
        Task { await Lookup.shared.forget(track) }
      } catch { NSApp.presentError(error) }
    }
  }
  private func cancelTrack() {
    artwork?.cancel()
    cover = nil
    reading?.cancel()
    song = nil
    sheet = nil
    pending = nil
    lookupBegan = nil
    lastPointer = nil
    pauseBegan = nil
    paused = nil
    stopped = nil
  }
  private func receive(_ state: Music.State) {
    guard following && !hidden else { return }
    let now = CACurrentMediaTime()
    if checking && checks == 0 {
      switch state {
      case .unavailable: NSLog("Clock check: Music permission unavailable")
      case .stopped: NSLog("Clock check: Music stopped")
      case .track(_, _, let playing): NSLog("Clock check: Music %@", playing ? "playing" : "paused")
      }
      checks += 1
    }
    switch state {
    case .unavailable:
      cancelTrack()
      message = "Check Music access in Automation"
      configure()
    case .stopped:
      if song == nil { updateMenu() }
      message = "Waiting for Music"
      guard song != nil && stopped == nil else { return }
      reading?.cancel()
      stopped = now
      paused = paused ?? clock.position(at: now)
      if sheet == nil {
        cancelTrack()
        configure()
      } else {
        schedule(24)
      }
    case .track(let track, let position, let playing):
      // Do not start an internet lookup for a previously paused track.
      if !playing && (song == nil || (song != track && stopped == nil)) {
        if song != nil {
          cancelTrack()
          configure()
        }
        updateMenu(pausedTrack: track)
        message = "Music paused"
        return
      }
      if !playing && stopped != nil { return }
      let changed = song != track || stopped != nil
      let wasPaused = paused != nil
      let moved = abs((paused ?? position) - position) > 0.05
      if changed { cancelTrack() }
      let drift = clock.position(at: now) - position
      let jumped = clock.sample(position, at: now, reset: changed || (wasPaused && playing))
      if checking && !jumped && !wasPaused {
        let mode = sheet?.timingDescription ?? (lookupBegan == nil ? "idle" : "looking")
        let state = playing ? "playing" : "paused"
        NSLog("Clock check %@, %@, difference %.1f ms", state, mode, drift * 1000)
        checks += 1
        checking = checks < 24
      }
      if jumped || moved { nextCheck = lyricTime(position) + 2 }
      if !changed, let sheet {
        let state = playing ? "" : "Paused · "
        let status = state + sheet.source + " · " + sheet.timingDescription
        if message != status { message = status }
      }
      if playing, let pauseBegan, let lookupBegan {
        self.lookupBegan = lookupBegan + now - pauseBegan
      }
      paused = playing ? nil : position
      pauseBegan = playing ? nil : (pauseBegan ?? now)
      if changed {
        song = track
        message = "Looking for timed lyrics…"
        lookupBegan = now
        configure()
        loadArtwork()
        let allowExtra = extra
        reading = Task { [weak self] in
          do {
            let match = try await Lookup.shared.resolve(track, extra: allowExtra) {
              [weak self] initial in
              await self?.accept(initial, for: track)
            }
            guard !Task.isCancelled, let self, self.song == track else { return }
            if let match {
              self.accept(match, for: track)
            } else {
              self.message = "No timed lyrics for this recording"
            }
          } catch {
            guard !Task.isCancelled, let self, self.song == track else { return }
            self.message = "Lyrics unavailable · retrying"
            try? await Task.sleep(for: .seconds(25))
            if !Task.isCancelled && self.song == track && self.sheet == nil {
              self.song = nil
              self.music.sample()
            }
          }
        }
      } else if let pending, moved || (playing && jumped && !wasPaused) {
        install(pending.sheet)
      } else if let stage {
        if let lookupBegan {
          if !playing {
            timer?.invalidate()
          } else if wasPaused && now - lookupBegan < 7.8 {
            schedule(20)
          }
          return
        }
        if !playing {
          if !wasPaused { schedule(24) }
          if moved {
            stage.draw(
              lyricTime(position), pointer: NSEvent.mouseLocation,
              state: .paused(now - (pauseBegan ?? now)))
          }
        } else if wasPaused {
          schedule(48)
        }
      }
    }
  }
  private func accept(_ result: Sheet, for track: Recording) {
    guard !Task.isCancelled, following, song == track, stopped == nil,
      sheet?.source != result.source
    else { return }
    if let sheet {
      if let pending, !result.improves(pending.sheet) { return }
      let t = lyricTime(paused ?? clock.position(at: CACurrentMediaTime()))
      let pickup = result.pickup(after: t, replacing: sheet)
      if pickup > t || paused != nil {
        pending = (result, pickup)
        return
      }
    }
    install(result)
  }
  private func install(_ result: Sheet) {
    pending = nil
    lookupBegan = nil
    sheet = result
    message = (paused == nil ? "" : "Paused · ") + result.source + " · " + result.timingDescription
    configure()
  }
  private func schedule(_ fps: Double) {
    if timer?.isValid == true && self.fps == fps { return }
    self.fps = fps
    timer?.invalidate()
    let tick = Timer(
      timeInterval: 1 / fps, target: self, selector: #selector(frame), userInfo: nil, repeats: true)
    RunLoop.main.add(tick, forMode: .common)
    timer = tick
  }

  func applicationDidChangeScreenParameters(_ notification: Notification) { configure() }
  @objc private func reload() { configure() }
  @objc private func switchDemo() {
    hidden.toggle()
    if following {
      if hidden { cancelTrack() }
      music.setEnabled(!hidden)
    } else if !hidden {
      clock.reset(at: CACurrentMediaTime())
    }
    configure()
  }

  private func configure() {
    guard item != nil, !preparing else { return }
    timer?.invalidate()
    timer = nil
    let prior = stage
    stage = nil
    defer { if stage == nil { prior?.panel.orderOut(nil) } }
    if hidden {
      updateMenu()
      message = "Hidden"
    } else if following && message == "Hidden" {
      message = "Waiting for Music"
    } else if !following {
      message = "Dock rehearsal"
    }
    toggle.title =
      following
      ? (hidden ? "Show lyrics" : "Hide lyrics") : (hidden ? "Show rehearsal" : "Hide rehearsal")
    if hidden || (following && sheet == nil && lookupBegan == nil) { return }
    guard let dock = Dock.measure(), dock.rect.width >= 400 else {
      timer = Timer.scheduledTimer(
        timeInterval: 2, target: self, selector: #selector(reload), userInfo: nil, repeats: false)
      return
    }
    do {
      let scale = Int(dock.screen.backingScaleFactor)
      if paintEngine?.scale != scale { paintEngine = try Painter(scale: scale) }
      let show = try Stage(
        dock, sheet: sheet, style: style.forSong(song, cover: cover), renderer: paintEngine,
        track: song)
      NSLog(
        "Dock %@ · zoom %.1f · window %d", NSStringFromRect(dock.rect), dock.magnification,
        dock.window)
      let position = lyricTime(paused ?? clock.position(at: CACurrentMediaTime()))
      nextCheck = position + 2
      if let lookupBegan {
        guard (pauseBegan ?? CACurrentMediaTime()) - lookupBegan < 7.8 else { return }
        show.listen(
          age: (pauseBegan ?? CACurrentMediaTime()) - lookupBegan, pointer: NSEvent.mouseLocation,
          position: position)
        stage = show
        show.present(replacing:prior)
        if paused == nil { schedule(20) }
        return
      }
      let now = CACurrentMediaTime()
      let pose =
        stopped.map { Interlude.stopped(now - $0) }
        ?? pauseBegan.map { Interlude.paused(now - $0) } ?? .playing
      show.draw(position, pointer: NSEvent.mouseLocation, state: pose)
      stage = show
      show.present(replacing:prior)
      schedule(stopped != nil || paused != nil ? 24 : 48)
    } catch {
      NSLog("Cannot start renderer: %@", String(describing: error))
      toggle.title = following ? "Retry lyrics" : "Retry rehearsal"
      hidden = true
    }
  }

  @objc private func frame() {
    guard let stage else { return }
    let now = CACurrentMediaTime()
    let t = lyricTime(paused ?? clock.position(at: now))
    if let stopped {
      let elapsed = now - stopped
      if elapsed > Interlude.exitTime || (elapsed > 4 && stage.departed) {
        cancelTrack()
        configure()
        return
      }
      stage.draw(t, pointer: NSEvent.mouseLocation, state: .stopped(elapsed))
      return
    }
    let pointer = NSEvent.mouseLocation
    if let lookupBegan {
      stage.listen(age: now - lookupBegan, pointer: pointer, position: t)
      if now - lookupBegan > 7.8 {
        stage.panel.orderOut(nil)
        timer?.invalidate()
      }
      return
    }
    if let pauseBegan {
      let age = now - pauseBegan
      let settled = age >= Interlude.settleTime
      // No GPU work once settled. Keep checking for pointer visits.
      if settled && fps == 5 && lastPointer == pointer { return }
      lastPointer = pointer
      stage.draw(t, pointer: pointer, state: .paused(age))
      if settled { schedule(stage.pointerSettled ? 5 : 24) }
      return
    }
    if let pending, t >= pending.at {
      install(pending.sheet)
      return
    }
    if inspectActing, directory != nil, !following, t >= 22 {
      let act: Interlude = t < 25 ? .paused(t - 22) : .stopped(t - 25)
      stage.draw(2.24, pointer: pointer, state: act)
      if t >= 25.5 + Interlude.exitTime {
        NSApp.terminate(nil)
        return
      }
    } else {
      stage.draw(t, pointer: pointer)
      schedule(stage.resting ? 15 : 48)
    }
    if t >= nextCheck {
      nextCheck = t + 2
      let dock = stage.dock
      let r = dock.rect
      if pointer.y > r.maxY + dock.magnification + 20
        && (Dock.hit(r.minX + 1, r.midY) != dock.window
          || Dock.hit(r.minX - 2, r.midY) == dock.window || r.maxY != dock.screen.visibleFrame.minY)
      {
        configure()
        return
      }
    }
    if !following, let first = captureTimes.first, t >= first, let directory {
      captureTimes.removeFirst()
      if #available(macOS 14.4, *) {
        let url = directory.appendingPathComponent(
          String(format: "frame-%05d.png", Int(first * 100)))
        Task { await self.inspect(stage.panel, url: url) }
      }
    }
  }

  // Development only. Capture this panel alone, using the process-scoped
  // window list. No desktop, other application windows or pointer.
  @available(macOS 14.4, *)
  private func inspect(_ panel: NSWindow, url: URL) async {
    do {
      let list = try await SCShareableContent.currentProcess
      guard let window = list.windows.first(where: { Int($0.windowID) == panel.windowNumber })
      else {
        NSLog("Overlay unavailable for inspection")
        return
      }
      let filter = SCContentFilter(desktopIndependentWindow: window)
      let options = SCStreamConfiguration()
      options.width = Int(panel.frame.width * panel.backingScaleFactor)
      options.height = Int(panel.frame.height * panel.backingScaleFactor)
      options.showsCursor = false
      options.ignoreShadowsSingleWindow = true
      options.shouldBeOpaque = false
      let image = try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: options)
      try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(
        to: url)
    } catch { NSLog("Inspection failed: %@", String(describing: error)) }
  }
}
