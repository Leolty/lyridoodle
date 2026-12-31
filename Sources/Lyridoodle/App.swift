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
    onlineItem.isHidden = !playing || !(conductor.song.map { Archive().imported($0) } ?? false)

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
    wardrobe.onFollow = { [weak self] in self?.follow($0) }
    wardrobe.onDelay = { [weak self] in
      UserDefaults.standard.set($0, forKey: "DelayMS")
      self?.conductor.retime()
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
