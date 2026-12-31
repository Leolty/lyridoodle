import AppKit

/// Follows the music, finds the words, and keeps the right stage on the Dock.
@MainActor final class Conductor {
  enum Status: Equatable {
    case resting, hidden, waiting, paused, searching, silent, offline, denied, rehearsal
    case singing(source: String, detail: String)

    var text: String {
      switch self {
      case .resting: return "Not following playback"
      case .hidden: return "Hidden"
      case .waiting: return "Waiting for playback"
      case .paused: return "Paused"
      case .searching: return "Looking for lyrics…"
      case .silent: return "No timed lyrics for this song"
      case .offline: return "Can’t reach the lyrics. Trying again soon"
      case .denied: return "Allow Lyridoodle in Privacy & Security > Automation"
      case .rehearsal: return "Rehearsing with our own words"
      case .singing(let source, let detail): return "\(detail) · \(source)"
      }
    }
  }
  typealias Finder =
    @Sendable (Recording, Bool, @escaping @Sendable (Sheet) async -> Void) async throws -> Sheet?

  var style = Style.saved {
    didSet {
      guard !(oldValue == style) else { return }
      if oldValue.useArtwork != style.useArtwork { loadCover() }
      restyle()
    }
  }
  /// Milliseconds. Positive draws the words later.
  var delay = UserDefaults.standard.integer(forKey: "DelayMS")
  var extra: Bool { UserDefaults.standard.bool(forKey: "ExtraLyrics") }
  /// Something in the menu or in Settings has to change.
  var changed: (() -> Void)?

  private(set) var status = Status.resting { didSet { if status != oldValue { note() } } }
  private(set) var song: Recording? { didSet { if song != oldValue { note() } } }
  private(set) var cover: Pigment? { didSet { if cover != oldValue { note() } } }
  /// What Music shows, even while it is paused and nothing is on the Dock.
  private(set) var resting: Recording? { didSet { if resting != oldValue { note() } } }

  private var noted = false
  /// Once for everything that changes together.
  private func note() {
    guard !noted else { return }
    noted = true
    DispatchQueue.main.async {
      self.noted = false
      self.changed?()
    }
  }

  let music = Music()
  private let find: Finder
  private let ticker = Ticker()
  var isTicking: Bool { ticker.rate > 0 }
  private let retryDelay: Duration
  private var painter: Painter?
  private(set) var stage: Stage?
  private var prepared = false
  private var rehearsing = false

  private var clock = Playback()
  private var sheet: Sheet?
  private var voice = Opening.Voice.unknown
  /// Where in the song the title starts, or the small credit.
  private var began: Double?, joined: Double?
  private var turn: (at: Double, artist: Artist)?
  private var pending: (sheet: Sheet, at: Double, row: Double, artist: Artist)?
  private var paused: (position: Double, since: Double)?
  private var stopped: Double?
  private var lookupID = 0
  private var reading: Task<Void, Never>?, artwork: Task<Void, Never>?, restyling: Task<Void, Never>?
  private(set) var shortDock = false { didSet { if shortDock != oldValue { note() } } }
  private var checked = 0.0
  private var lastPointer: CGPoint?

  init(find: Finder? = nil, prepareStage: Bool = true, retryDelay: Duration = .seconds(25)) {
    self.retryDelay = retryDelay
    self.find = find ?? { try await Lookup.shared.resolve($0, extra: $1, early: $2) }
    music.update = { [weak self] in self?.receive($0) }
    ticker.tick = { [weak self] in self?.frame($0) }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(moved), name: NSWorkspace.activeSpaceDidChangeNotification,
      object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(moved), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    guard prepareStage else { return }
    Task {
      await Task.detached(priority: .userInitiated) { Painter.prepare() }.value
      prepared = true
      if song != nil { build() }
    }
  }

  // MARK: What to follow

  func follow() {
    clear()
    rehearsing = false
    resting = nil
    status = .waiting
    music.setEnabled(true)
  }
  func rest(_ status: Status = .resting) {
    music.setEnabled(false)
    clear()
    rehearsing = false
    resting = nil
    self.status = status
  }
  func rehearse() {
    music.setEnabled(false)
    clear()
    rehearsing = true
    resting = nil
    status = .rehearsal
    begin(Rehearsal.track, at: 0, since: CACurrentMediaTime())
  }

  func retime() {
    delay = UserDefaults.standard.integer(forKey: "DelayMS")
    if stage != nil { build() }
  }
  /// Ask again, after a file or a source was added or taken away.
  func lookAgain() {
    guard let track = song, !rehearsing, stopped == nil else { return }
    lookupID += 1
    let id = lookupID
    reading?.cancel()
    Task {
      await Lookup.shared.forget(track)
      guard song == track, lookupID == id else { return }
      sheet = nil
      turn = nil
      pending = nil
      voice = .unknown
      status = .searching
      build(seamless: true)
      read(track)
    }
  }
  func use(_ local: Sheet, for track: Recording) {
    Task { await Lookup.shared.forget(track) }
    guard song == track, stopped == nil else { return }
    lookupID += 1
    reading?.cancel()
    sheet = nil
    turn = nil
    pending = nil
    accept(local, for: track)
  }

  private func clear() {
    lookupID += 1
    reading?.cancel()
    artwork?.cancel()
    restyling?.cancel()
    ticker.stop()
    stage?.panel.orderOut(nil)
    stage = nil
    song = nil
    cover = nil
    sheet = nil
    voice = .unknown
    began = nil
    joined = nil
    turn = nil
    pending = nil
    paused = nil
    stopped = nil
    lastPointer = nil
    shortDock = false
  }

  // MARK: Music

  private func lyric(_ position: Double) -> Double {
    max(0, position - (rehearsing ? 0 : Double(delay) / 1000))
  }
  private func position(at time: Double) -> Double {
    lyric(paused?.position ?? clock.position(at: time))
  }
  private var now: Double { position(at: CACurrentMediaTime()) }

  func receive(_ state: Music.State) {
    guard !rehearsing else { return }
    switch state {
    case .denied:
      resting = nil
      clear()
      status = .denied
    case .stopped:
      resting = nil
      guard song != nil, stopped == nil else {
        if song == nil { status = .waiting }
        return
      }
      leave()
    case .track(let track, let position, let playing, let at):
      resting = track
      if !playing, song != track {
        // Something else was chosen while it was paused. Wait for play.
        if song != nil { clear() }
        status = .paused
        return
      }
      if song != track || (stopped != nil && playing) {
        begin(track, at: position, since: at)
        return
      }
      if stopped == nil { keepTime(position, playing: playing, at: at) }
    }
  }

  /// Wake up and walk home.
  private func leave() {
    lookupID += 1
    reading?.cancel()
    artwork?.cancel()
    status = .waiting
    let time = CACurrentMediaTime()
    if paused == nil { paused = (clock.position(at: time), time) }
    stopped = time
    if stage == nil { clear() } else { run(60) }
  }

  private func begin(_ track: Recording, at position: Double, since time: Double) {
    let prior = stage
    ticker.stop()
    stage = nil
    clear()
    stage = prior
    clock.reset(at: time, position: position)
    song = track
    let t = now
    // The last song leaves the Dock first. Nobody is there twice.
    if t < 3.2 { began = prior == nil ? t : t + 0.24 } else { joined = t }
    status = rehearsing ? .rehearsal : .searching
    loadCover()
    if rehearsing {
      accept(Rehearsal.sheet, for: track)
    } else {
      build()
      read(track)
    }
  }

  private func keepTime(_ position: Double, playing: Bool, at time: Double) {
    if playing {
      let resumedAfterSeek = paused.map { abs($0.position - position) > 0.22 } ?? false
      let wasPaused = paused != nil
      paused = nil
      let jumped = clock.sample(position, at: time, reset: wasPaused)
      if wasPaused { statusOfSheet() }
      if resumedAfterSeek || (jumped && !wasPaused) { seek() }
      if wasPaused, stage != nil { run(60) }
    } else {
      let before = paused?.position
      if paused == nil {
        paused = (position, CACurrentMediaTime())
        statusOfSheet()
        if stage != nil { run(30) }
      } else if let before, abs(before - position) > 0.05 {
        paused?.position = position
        seek()
      }
    }
  }
  private func seek() {
    let t = now
    if let next = pending {
      pending = nil
      sheet = next.sheet
      turn = nil
      statusOfSheet()
    }
    began = t < 1.5 ? t : nil
    joined = nil
    if case .at(let first, _) = voice { voice = .at(first, known: t) }
    build()
  }

  // MARK: The words

  private func read(_ track: Recording) {
    lookupID += 1
    reading?.cancel()
    let id = lookupID
    let extra = extra
    let find = find
    reading = Task { [weak self] in
      do {
        let found = try await find(track, extra) { [weak self] early in
          await self?.receiveEarly(early, for: track, id: id)
        }
        guard !Task.isCancelled, let self, self.song == track else { return }
        if let found {
          self.accept(found, for: track)
        } else if let saved = await self.music.embedded(track) {
          self.receiveEarly(saved, for: track, id: id)
        } else if !Task.isCancelled && self.lookupID == id {
          self.nothing(.silent)
        }
      } catch {
        guard !Task.isCancelled, let self, self.song == track else { return }
        guard self.sheet == nil else { return }
        if let saved = await self.music.embedded(track) {
          self.receiveEarly(saved, for: track, id: id)
          return
        }
        guard !Task.isCancelled, self.lookupID == id else { return }
        self.nothing(.offline)
        try? await Task.sleep(for: self.retryDelay)
        guard !Task.isCancelled, self.song == track, self.sheet == nil else { return }
        self.read(track)
      }
    }
  }
  private func receiveEarly(_ early: Sheet, for track: Recording, id: Int) {
    guard id == lookupID else { return }
    accept(early, for: track)
  }
  private func nothing(_ reason: Status) {
    guard sheet == nil else { return }
    status = paused == nil ? reason : .paused
    if case .unknown = voice {
      voice = .none(known: now)
      if stage != nil { build(seamless: true) }
    }
  }

  private func accept(_ found: Sheet, for track: Recording) {
    guard !Task.isCancelled, song == track, stopped == nil, let first = found.rows.first else { return }
    let t = now
    if let current = sheet {
      guard found.improves(current) else { return }
      if let plan = stage?.plan, t > (current.rows.first?.start ?? 0) - 0.4 {
        if let next = found.takeover(from: plan, after: t) {
          pending = (found, next.at, next.row, next.artist)
        }
        return
      }
      sheet = found
      if case .stage(let opening) = stage?.billing, t < opening.trip.leave {
        voice = .at(first.start, known: t)
      }
    } else {
      sheet = found
      if case .stage(let opening) = stage?.billing, t >= opening.trip.leave {
        // He has given up and left. Start with the words alone.
        began = nil
      }
      voice = .at(first.start, known: t)
    }
    statusOfSheet()
    build(seamless: true)
  }
  private func statusOfSheet() {
    guard !rehearsing else { return }
    if paused != nil {
      status = .paused
    } else if let sheet {
      status = .singing(source: sheet.source, detail: sheet.timingDescription)
    } else if status == .paused {
      status = voice == .unknown ? .searching : .silent
    }
  }

  // MARK: Paint

  private func loadCover() {
    artwork?.cancel()
    cover = nil
    guard style.useArtwork, let track = song, !rehearsing else { return }
    artwork = Task(priority: .utility) {
      guard let data = await music.cover(of: track), !Task.isCancelled else { return }
      let paint = await Task.detached(priority: .userInitiated) { Pigment.cover(data) }.value
      guard let paint, !Task.isCancelled, song == track else { return }
      cover = paint
      if stage != nil { build(seamless: true) }
    }
  }
  private func restyle() {
    restyling?.cancel()
    guard stage != nil else { return }
    restyling = Task {
      try? await Task.sleep(for: .milliseconds(120))
      if !Task.isCancelled { build() }
    }
  }

  // MARK: The stage

  @objc private func moved() {
    guard song != nil, prepared else { return }
    let measured = Dock.measure()
    if let stage, let measured, measured.same(as: stage.dock) { return }
    build(measured: measured, remeasure: true)
  }

  private func build(seamless: Bool = false, measured: Dock? = nil, remeasure: Bool = false) {
    guard prepared, let song else { return }
    let prior = stage
    // Never repeat the window-server search just because a cover arrived,
    // lyrics improved or a different song took the same stage.
    let location = remeasure ? measured : (prior?.dock ?? Dock.measure())
    shortDock = location.map { $0.rect.width < 340 } ?? false
    guard let dock = location, !shortDock else {
      // Hidden, on the side, or behind a full-screen app. Look again soon.
      stage = nil
      prior?.panel.orderOut(nil)
      ticker.run(0.5, in: nil)
      return
    }
    let t = now
    if sheet == nil, began == nil, joined.map({ t > $0 + Opening.corner }) ?? true {
      stage = nil
      prior?.panel.orderOut(nil)
      ticker.stop()
      return
    }
    do {
      let scale = Int(dock.screen.backingScaleFactor)
      if painter?.scale != scale { painter = try Painter(scale: scale) }
      var look = style.forSong(song, cover: cover)
      if dock.rect.width < 380 { look.size = min(look.size, 18) }
      let next = try Stage(
        dock, sheet: sheet, style: look, renderer: painter,
        track: song, began: began, voice: voice, joined: joined, turn: turn)
      let same: Bool
      switch (prior?.billing, next.billing) {
      case (.stage, .stage), (.corner, .corner), (nil, nil): same = seamless && prior?.track == song
      case (.stage(let opening), .corner):
        // Still on his way in. He doesn't notice that there is no title.
        same = seamless && prior?.track == song && t < opening.began + 0.6
      default: same = false
      }
      next.draw(t, pointer: NSEvent.mouseLocation, state: state(CACurrentMediaTime()))
      next.present(replacing: prior, seamless: same)
      stage = next
      checked = CACurrentMediaTime()
      run(paused == nil ? next.tempo.rawValue : 30)
    } catch {
      NSLog("Lyridoodle can’t draw: %@", String(describing: error))
      rest()
    }
  }
  private func run(_ rate: Double) { ticker.run(rate, in: stage?.panel.contentView) }
  private func state(_ time: Double) -> Interlude {
    if let stopped { return .stopped(time - stopped) }
    if let paused { return .paused(time - paused.since) }
    return .playing
  }

  private func switchTo(_ next: (sheet: Sheet, at: Double, row: Double, artist: Artist)) {
    pending = nil
    sheet = next.sheet
    turn = (next.row, next.artist)
    began = nil
    joined = nil
    if case .corner(let since) = stage?.billing, now < since + Opening.corner { joined = since }
    statusOfSheet()
    build(seamless: true)
  }

  private func frame(_ time: Double) {
    guard let stage else {
      build()
      return
    }
    let pointer = NSEvent.mouseLocation
    let t = position(at: time)
    if stopped != nil {
      stage.draw(t, pointer: pointer, state: state(time))
      if case .stopped(let age) = state(time), age > Interlude.exitTime || (age > 4 && stage.departed)
      {
        clear()
        status = .waiting
      }
      return
    }
    if let paused {
      let settled = time - paused.since >= Interlude.settleTime
      // Nothing moves any more. Only look out for the pointer.
      if settled, ticker.rate == 5, lastPointer == pointer { return }
      lastPointer = pointer
      stage.draw(t, pointer: pointer, state: state(time))
      run(settled ? (stage.pointerSettled ? 5 : 30) : 30)
      return
    }
    if let next = pending, t >= next.at {
      // A timing adjustment or a dropped frame can skip the planned boundary.
      // Never jump into a word that has already started.
      if t > next.row + 0.05, let plan = stage.plan {
        pending = next.sheet.takeover(from: plan, after: t).map {
          (next.sheet, $0.at, $0.row, $0.artist)
        }
      } else {
        switchTo(next)
        return
      }
    }
    // Asking AppKit about window positions can flush a pending layer
    // transaction. Finish the hit tests before touching this frame's layers.
    if time - checked > 2 {
      checked = time
      let dock = stage.dock
      if pointer.y > dock.rect.maxY + dock.magnification + 20, !dock.stands {
        build(measured: Dock.measure(), remeasure: true)
        return
      }
    }
    stage.draw(t, pointer: pointer)
    run(stage.tempo.rawValue)
    if stage.plan == nil, voice != .unknown {
      let over: Bool
      switch stage.billing {
      case .stage: over = stage.departed
      case .corner(let since): over = t > since + Opening.corner
      case nil: over = true
      }
      if over {
        // The song goes on without words, and without anybody on the Dock.
        began = nil
        joined = nil
        stage.panel.orderOut(nil)
        self.stage = nil
        ticker.stop()
        return
      }
    }
    if rehearsing, t > Rehearsal.length {
      begin(Rehearsal.track, at: 0, since: time)
      return
    }
  }
}

/// A song that doesn't exist, for trying Lyridoodle without Music.
enum Rehearsal {
  static let track = Recording(
    title: "Paper Moons", artist: "The Apricot Sea", duration: 48, genre: "Folk")
  static let sheet = Sheet(rows: Phrase.rows(Phrase.demo, from: 4.6), source: "Rehearsal")
  static var length: Double { (sheet.rows.last?.end ?? 0) + 6 }
}
