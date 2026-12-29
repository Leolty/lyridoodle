import AppKit
import ScreenCaptureKit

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
  private var captureTimes: [Double] = []
  private var inspectActing = false
  private var directory: URL?
  private var nextCheck = 0.0
  private let music = Music()
  private var settings: Settings?
  private var style = Style.saved
  private var following = false
  private var song: Recording? { didSet { settings?.nowPlaying(song) } }
  private var sheet: Sheet?
  private var reading: Task<Void, Never>?
  private var refresh: Task<Void, Never>?
  private var paused: Double?
  private var stopped: Double?
  private var pauseBegan: Double?
  private var message = "Dock rehearsal" {
    didSet {
      settings?.status.stringValue = message
      item?.menu?.items.first?.title = message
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
    item.button?.image = NSImage(
      systemSymbolName: "pencil.tip", accessibilityDescription: "Lyridoodle")
    let menu = NSMenu()
    menu.addItem(withTitle: "Lyridoodle · Dock rehearsal", action: nil, keyEquivalent: "")
    toggle = menu.addItem(withTitle: "", action: #selector(switchDemo), keyEquivalent: "")
    toggle.target = self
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
      self.style = value
      self.refresh?.cancel()
      self.refresh = Task {
        try? await Task.sleep(for: .milliseconds(150))
        if !Task.isCancelled { self.configure() }
      }
    }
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
    makeSettings().show(following: following, message: message, recording: song)
  }
  private func cancelTrack() {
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
    switch state {
    case .unavailable:
      cancelTrack()
      message = "Check Music access in Automation"
      configure()
    case .stopped:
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
        message = "Music paused"
        return
      }
      if !playing && stopped != nil { return }
      let changed = song != track || stopped != nil
      let wasPaused = paused != nil
      let moved = abs((paused ?? position) - position) > 0.05
      if changed { cancelTrack() }
      let jumped = clock.sample(position, at: now, reset: changed || (wasPaused && playing))
      if jumped || moved { nextCheck = position + 2 }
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
        reading = Task { [weak self] in
          do {
            let match = try await Lookup.shared.resolve(track) { [weak self] initial in
              await self?.accept(initial, for: track)
            }
            guard !Task.isCancelled, let self, self.song == track else { return }
            if let match {
              self.accept(match, for: track)
            } else {
              self.lookupBegan = nil
              self.message = "No timed lyrics for this recording"
              self.configure()
            }
          } catch {
            guard !Task.isCancelled, let self, self.song == track else { return }
            self.lookupBegan = nil
            self.message = "Lyrics unavailable · retrying"
            self.configure()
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
        if lookupBegan != nil {
          if !playing { timer?.invalidate() } else if wasPaused { schedule(20) }
          return
        }
        if !playing {
          if !wasPaused { schedule(24) }
          if moved {
            stage.draw(
              position, pointer: NSEvent.mouseLocation, state: .paused(now - (pauseBegan ?? now)))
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
      let t = paused ?? clock.position(at: CACurrentMediaTime())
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
    message = result.source + " · " + result.timingDescription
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
    stage?.panel.orderOut(nil)
    stage = nil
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
      let show = try Stage(dock, sheet: sheet, style: style.forSong(song), renderer: paintEngine)
      stage = show
      NSLog(
        "Dock %@ · zoom %.1f · window %d", NSStringFromRect(dock.rect), dock.magnification,
        dock.window)
      let position = paused ?? clock.position(at: CACurrentMediaTime())
      nextCheck = position + 2
      if let lookupBegan {
        show.listen(
          age: (pauseBegan ?? CACurrentMediaTime()) - lookupBegan, pointer: NSEvent.mouseLocation)
        show.panel.orderFrontRegardless()
        if paused == nil { schedule(20) }
        return
      }
      let now = CACurrentMediaTime()
      let pose =
        stopped.map { Interlude.stopped(now - $0) }
        ?? pauseBegan.map { Interlude.paused(now - $0) } ?? .playing
      show.draw(position, pointer: NSEvent.mouseLocation, state: pose)
      show.panel.orderFrontRegardless()
      schedule(paused == nil ? 48 : 24)
    } catch {
      NSLog("Cannot start renderer: %@", String(describing: error))
      toggle.title = following ? "Retry lyrics" : "Retry rehearsal"
      hidden = true
    }
  }

  @objc private func frame() {
    guard let stage else { return }
    let now = CACurrentMediaTime()
    let t = paused ?? clock.position(at: now)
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
      stage.listen(age: now - lookupBegan, pointer: pointer)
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
