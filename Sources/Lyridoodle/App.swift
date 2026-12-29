import AppKit
import ScreenCaptureKit

@main
@MainActor
final class App: NSObject, NSApplicationDelegate {
  private var stage: Stage?
  private var timer: Timer?
  private var start = 0.0
  private var hidden = false
  private var item: NSStatusItem!
  private var toggle: NSMenuItem!
  private var captureTimes: [Double] = []
  private var directory: URL?
  private var nextCheck = 0.0

  static func main() {
    let app = NSApplication.shared
    let delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let args = CommandLine.arguments
    if let i = args.firstIndex(of: "--inspect"), i + 1 < args.count {
      directory = URL(fileURLWithPath: args[i + 1])
      captureTimes = [0.55, 2.3, 5.25, 9.92, 10.28, 10.95, 11.66, 12.65, 14.9, 20.7, 21.65]
    }
    hidden = args.contains("--hidden")
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(
      systemSymbolName: "pencil.tip", accessibilityDescription: "Lyridoodle")
    let menu = NSMenu()
    menu.addItem(withTitle: "Lyridoodle · Dock rehearsal", action: nil, keyEquivalent: "")
    toggle = menu.addItem(withTitle: "", action: #selector(switchDemo), keyEquivalent: "")
    toggle.target = self
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "Quit Lyridoodle", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    item.menu = menu
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(reload),
      name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    configure()
  }

  func applicationDidChangeScreenParameters(_ notification: Notification) { configure() }
  @objc private func reload() { configure() }
  @objc private func switchDemo() {
    hidden.toggle()
    configure()
  }

  private func configure() {
    guard item != nil else { return }
    timer?.invalidate()
    timer = nil
    stage?.panel.orderOut(nil)
    stage = nil
    toggle.title = hidden ? "Show rehearsal" : "Hide rehearsal"
    if hidden { return }
    guard let dock = Dock.measure(), dock.rect.width >= 400 else {
      timer = Timer.scheduledTimer(
        timeInterval: 2, target: self, selector: #selector(reload), userInfo: nil, repeats: false)
      return
    }
    do {
      let show = try Stage(dock)
      stage = show
      NSLog(
        "Dock %@ · zoom %.1f · window %d", NSStringFromRect(dock.rect), dock.magnification,
        dock.window)
      start = CACurrentMediaTime()
      nextCheck = 2
      show.draw(0, pointer: NSEvent.mouseLocation)
      show.panel.orderFrontRegardless()
      let tick = Timer(
        timeInterval: 1.0 / 60, target: self, selector: #selector(frame), userInfo: nil,
        repeats: true)
      RunLoop.main.add(tick, forMode: .common)
      timer = tick
    } catch {
      NSLog("Cannot start renderer: %@", String(describing: error))
      toggle.title = "Retry rehearsal"
      hidden = true
    }
  }

  @objc private func frame() {
    guard let stage else { return }
    let t = CACurrentMediaTime() - start
    let pointer = NSEvent.mouseLocation
    stage.draw(t, pointer: pointer)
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
    if let first = captureTimes.first, t >= first, let directory {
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
  private func inspect(_ panel: NSPanel, url: URL) async {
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
