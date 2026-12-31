import AppKit
import UniformTypeIdentifiers

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let conductor = Conductor()
  private lazy var wardrobe = makeWardrobe()
  private lazy var settings = makeSettings()
  private var item: NSStatusItem!
  private let songItem = NSMenuItem(), artistItem = NSMenuItem(), statusItem = NSMenuItem()
  private var toggle: NSMenuItem!, plainItem: NSMenuItem!, fileItem: NSMenuItem!, onlineItem: NSMenuItem!
  private var versionItem: NSMenuItem!
  private var choosing: Task<Void, Never>?
  private var following = UserDefaults.standard.bool(forKey: "FollowMusic")
  private var hidden = false

  static func main() {
    let app = NSApplication.shared
    let delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    Task.detached(priority: .utility) { Archive().prune() }
    makeMenu()
    conductor.changed = { [weak self] in self?.refresh() }
    if following {
      conductor.follow()
    } else {
      // Show what it does before asking for anything.
      conductor.rehearse()
      settings.show()
    }
    refresh()
  }
  /// Opened again from the Finder: that is how people look for the settings.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    showSettings()
    return false
  }

  // MARK: The menu

  private func makeMenu() {
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = MenuMark.image()
    item.button?.setAccessibilityLabel("Lyridoodle")
    let menu = NSMenu()
    menu.delegate = self
    for line in [songItem, artistItem, statusItem] {
      line.isEnabled = false
      menu.addItem(line)
    }
    func add(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
      let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
      entry.target = self
      return entry
    }
    menu.addItem(.separator())
    toggle = add("", #selector(toggleLyrics))
    plainItem = add("Doodless", #selector(toggleDoodles))
    versionItem = add("Choose Lyrics…", #selector(chooseLyrics))
    fileItem = add("Use a Lyrics File for This Song…", #selector(loadFile))
    onlineItem = add("Use Online Lyrics Again", #selector(forgetFile))
    menu.addItem(.separator())
    _ = add("Settings…", #selector(showSettings), ",")
    menu.addItem(
      withTitle: "Quit Lyridoodle", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    item.menu = menu
  }
  func menuNeedsUpdate(_ menu: NSMenu) { refresh() }

  private func refresh() {
    let status = conductor.status
    let song = status == .rehearsal ? nil : conductor.song ?? conductor.resting
    func short(_ s: String) -> String { s.count > 46 ? String(s.prefix(44)) + "…" : s }
    songItem.title = song.map { short($0.title) } ?? "Lyridoodle"
    artistItem.title = song.map { short($0.artist) } ?? ""
    artistItem.isHidden = song?.artist.isEmpty ?? true
    let advice = Dock.problem.map { "\($0), so they have a place to stand" }
    let guidance = advice ?? (conductor.shortDock ? "Add icons to the Dock or increase its size" : nil)
    statusItem.title = guidance ?? status.text
    toggle.title =
      following
      ? (hidden ? "Show Lyrics" : "Hide Lyrics")
      : (status == .rehearsal ? "Stop the Rehearsal" : "Rehearse on the Dock")
    plainItem.state = wardrobe.style.doodless == true ? .on : .off
    let playing = following && conductor.song != nil
    fileItem.isHidden = !playing
    let imported = conductor.song.map { Archive().imported($0) } ?? false
    versionItem.isHidden = !playing || imported
    onlineItem.title = imported ? "Remove Imported Lyrics" : "Use Automatic Lyrics"
    onlineItem.isHidden = !playing || !(imported || (conductor.song.map { Archive().chosen($0) } ?? false))

    wardrobe.following = following
    wardrobe.trouble = status == .denied
    wardrobe.status =
      guidance ?? song.flatMap { conductor.song == nil ? nil : "\($0.title): \(status.text)" }
      ?? status.text
    wardrobe.song = status == .rehearsal ? nil : conductor.song
    wardrobe.cover = conductor.cover
  }

  // MARK: Following

  private func follow(_ value: Bool) {
    following = value
    hidden = false
    UserDefaults.standard.set(value, forKey: "FollowMusic")
    if value { conductor.follow() } else { conductor.rest() }
    refresh()
  }
  @objc private func toggleLyrics() {
    if following {
      hidden.toggle()
      if hidden { conductor.rest(.hidden) } else { conductor.follow() }
    } else if conductor.status == .rehearsal {
      conductor.rest()
    } else {
      conductor.rehearse()
    }
    refresh()
  }

  @objc private func toggleDoodles() {
    wardrobe.style.doodless = wardrobe.style.doodless == true ? nil : true
    refresh()
  }

  // MARK: Settings

  private func makeWardrobe() -> Wardrobe {
    let wardrobe = Wardrobe(style: conductor.style)
    wardrobe.onStyle = { [weak self] style in
      style.save()
      self?.conductor.style = style
    }
    wardrobe.onPlayer = { [weak self] player in
      self?.choosing?.cancel()
      self?.versionItem.title = "Choose Lyrics…"
      UserDefaults.standard.set(player.rawValue, forKey: "Player")
      guard let self, self.following, !self.hidden else { return }
      self.conductor.follow()
    }
    wardrobe.onFollow = { [weak self] in self?.follow($0) }
    wardrobe.onDelay = { [weak self] in
      UserDefaults.standard.set($0, forKey: "DelayMS")
      self?.conductor.retime()
    }
    wardrobe.onEmbedded = { [weak self] value in
      UserDefaults.standard.set(value, forKey: "EmbeddedLyrics")
      self?.conductor.lookAgain()
    }
    wardrobe.onExtra = { [weak self] in
      UserDefaults.standard.set($0, forKey: "ExtraLyrics")
      self?.conductor.lookAgain()
    }
    return wardrobe
  }
  private func makeSettings() -> SettingsWindow {
    let window = SettingsWindow(wardrobe)
    window.onClose = { [weak self] in
      // Nothing was connected. Leave the Dock as it was.
      guard let self, !self.following else { return }
      self.conductor.rest()
    }
    return window
  }
  @objc private func showSettings() { settings.show() }

  // MARK: Your own lyrics

  @objc private func chooseLyrics() {
    guard let track = conductor.song else { return }
    choosing?.cancel()
    versionItem.title = "Looking for Versions…"
    choosing = Task {
      defer { if !Task.isCancelled { versionItem.title = "Choose Lyrics…" } }
      do {
        let choices = try await Lookup.shared.alternatives(track)
        guard !Task.isCancelled, conductor.song == track, !Archive().imported(track) else { return }
        let alert = NSAlert()
        alert.messageText = track.title
        NSApp.activate(ignoringOtherApps: true)
        guard !choices.isEmpty else {
          alert.informativeText = "No timed versions found. You can still choose a local LRC or TTML file from the menu."
          alert.runModal()
          return
        }
        alert.informativeText = "Choose a version for this recording. You can return to automatic matching in the menu."
        let preview = VersionPreview(choices)
        alert.accessoryView = preview.view
        alert.addButton(withTitle: "Use These Lyrics")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn, conductor.song == track else { return }
        let sheet = choices[preview.picker.indexOfSelectedItem].sheet
        try Archive().choose(sheet, for: track)
        conductor.use(sheet, for: track)
      } catch {
        if !Task.isCancelled && conductor.song == track { NSApp.presentError(error) }
      }
    }
  }
  @objc private func forgetFile() {
    guard let song = conductor.song else { return }
    do {
      try Archive().remove(song)
      conductor.lookAgain()
    } catch { NSApp.presentError(error) }
  }
  @objc private func loadFile() {
    guard let track = conductor.song else { return }
    let panel = NSOpenPanel()
    panel.message =
      "Choose an LRC or TTML file for “\(track.title)” by \(track.artist). A copy stays on this Mac."
    panel.allowedContentTypes = ["lrc", "ttml", "xml"].compactMap { UTType(filenameExtension: $0) }
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { [weak self] response in
      guard let self, response == .OK, let url = panel.url else { return }
      do {
        guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) < 2_000_000,
          let local = Archive.parse(
            try Data(contentsOf: url), duration: track.duration, source: Archive.own)
        else {
          let alert = NSAlert()
          alert.messageText = "This file has no timing for this song"
          alert.informativeText = "Choose an LRC or TTML file that is as long as the song."
          alert.runModal()
          return
        }
        try Archive().store(local, for: track, manual: true)
        self.conductor.use(local, for: track)
      } catch { NSApp.presentError(error) }
    }
  }
}

@MainActor private final class VersionPreview: NSObject {
  let picker = NSPopUpButton(frame: NSRect(x: 0, y: 88, width: 340, height: 26))
  let view = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 114))
  let detail = NSTextField(labelWithString: "")
  let choices: [Lookup.Choice]
  init(_ choices: [Lookup.Choice]) {
    self.choices = choices
    super.init()
    for (i, item) in choices.enumerated() {
      let duration = item.seconds.map { String(format: "%d:%02d", Int($0) / 60, Int($0) % 60) } ?? ""
      let name = [item.sheet.source, duration, item.credit, item.album].filter { !$0.isEmpty }.joined(separator: " · ")
      picker.addItem(withTitle: "\(i + 1). \(name)")
    }
    picker.target = self
    picker.action = #selector(show)
    detail.frame = NSRect(x: 4, y: 0, width: 332, height: 80)
    detail.maximumNumberOfLines = 4
    detail.lineBreakMode = .byTruncatingTail
    view.addSubview(picker)
    view.addSubview(detail)
    show()
  }
  @objc func show() {
    let sheet = choices[picker.indexOfSelectedItem].sheet
    detail.stringValue = ([sheet.timingDescription] + sheet.rows.prefix(3).map {
      String(format: "%d:%02d   %@", Int($0.start) / 60, Int($0.start) % 60, $0.text)
    }).joined(separator: "\n")
  }
}
