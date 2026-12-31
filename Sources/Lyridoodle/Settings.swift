import AppKit
import ServiceManagement
import SwiftUI

/// What the settings show, and what happens when they change.
@MainActor final class Wardrobe: ObservableObject {
  @Published var style: Style { didSet { if style != oldValue { onStyle?(style) } } }
  @Published var player = Player.saved
  var onPlayer: ((Player) -> Void)?
  @Published var following = false
  @Published var status = ""
  @Published var song: Recording?
  @Published var cover: Pigment?
  @Published var delay = UserDefaults.standard.integer(forKey: "DelayMS")
  @Published var embedded = UserDefaults.standard.bool(forKey: "EmbeddedLyrics")
  var onEmbedded: ((Bool) -> Void)?
  @Published var extra = UserDefaults.standard.bool(forKey: "ExtraLyrics")
  @Published var login = SMAppService.mainApp.status == .enabled
  @Published var trouble = false
  /// Only for the window itself.
  @Published var night: Bool?
  @Published var editingGenres = false

  var onStyle: ((Style) -> Void)?
  var onFollow: ((Bool) -> Void)?
  var onDelay: ((Int) -> Void)?
  var onExtra: ((Bool) -> Void)?

  init(style: Style) { self.style = style }

  func openAtLogin(_ value: Bool) {
    do {
      if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    } catch { NSLog("Open at login: %@", error.localizedDescription) }
    login = SMAppService.mainApp.status == .enabled
  }
}

struct SettingsView: View {
  @ObservedObject var wardrobe: Wardrobe
  @Environment(\.colorScheme) private var scheme

  private var look: Style { wardrobe.style.forSong(wardrobe.song ?? Self.sample, cover: wardrobe.cover) }
  private static let sample = Recording(title: "Paper Moons", artist: "", duration: 60, genre: "Folk")

  var body: some View {
    VStack(spacing: 0) {
      PreviewView(style: look, dark: wardrobe.night ?? (scheme == .dark))
        .frame(width: PreviewDock.size.width, height: PreviewDock.size.height)
        .overlay(alignment: .topTrailing) {
          Button {
            wardrobe.night = !(wardrobe.night ?? (scheme == .dark))
          } label: {
            Image(systemName: "circle.lefthalf.filled").font(.system(size: 13, weight: .medium))
              .foregroundStyle((wardrobe.night ?? (scheme == .dark)) ? .white.opacity(0.7) : .black.opacity(0.5))
              .frame(width: 28, height: 28).contentShape(Rectangle())
          }
          .buttonStyle(.plain).padding(6)
          .help("Try the look on a light or a dark background")
          .accessibilityLabel("Switch the background of the preview")
        }
      Divider()
      Form {
        music
        lettering
        paint
        details
      }
      .formStyle(.grouped)
      .scrollContentBackground(.hidden)
    }
    .frame(width: PreviewDock.size.width)
    .sheet(isPresented: $wardrobe.editingGenres) { GenreList(wardrobe: wardrobe) }
  }

  private var music: some View {
    Section {
      Toggle(
        isOn: Binding(
          get: { wardrobe.following }, set: { wardrobe.onFollow?($0) })
      ) {
        Text("Follow \(wardrobe.player.rawValue)").fontWeight(.medium)
        Text(wardrobe.status)
      }
      .toggleStyle(.switch)
      Picker("Player", selection: $wardrobe.player) {
        ForEach(Player.allCases, id: \.self) { player in Text(player.rawValue).tag(player) }
      }
      .pickerStyle(.segmented)
      .onChange(of: wardrobe.player) { _, player in wardrobe.onPlayer?(player) }
      if wardrobe.trouble {
        Button("Open Privacy & Security…") {
          NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
        }
      }
    } footer: {
      Text(
        "Lyridoodle sends the song title and artist to LRCLIB. It searches the AMLL catalog on your Mac and requests matching files from GitHub. Album artwork stays on your Mac."
      )
      .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private var lettering: some View {
    Section("Lettering") {
      if let song = wardrobe.song, wardrobe.style.family == Style.byGenre {
        LabeledContent(song.genre.isEmpty ? "Default" : Style.genres[Style.group(song.genre)].name, value: look.family)
          .font(.caption).foregroundStyle(.secondary)
      }
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
        ForEach(Typeface.all, id: \.name) { face in
          Chip(selected: wardrobe.style.family == face.name) {
            wardrobe.style.family = face.name
          } label: {
            Text(face.name).font(Font(face.font(16) as CTFont)).lineLimit(1).fixedSize()
          }
          .help(face.label)
          .accessibilityLabel("\(face.name), \(face.label)")
        }
      }
      .padding(.vertical, 3)
      HStack {
        Toggle(
          "Choose by genre",
          isOn: Binding(
            get: { wardrobe.style.family == Style.byGenre },
            set: { wardrobe.style.chooseByGenre($0, fallback: look.family) }))
        Button("Edit…") { wardrobe.editingGenres = true }
      }
      Picker("Size", selection: $wardrobe.style.size) {
        ForEach(Array(zip(Style.sizes, ["Small", "Medium", "Large"])), id: \.0) { Text($1).tag($0) }
      }
      .pickerStyle(.segmented)
    }
  }

  private var paint: some View {
    Section("Paint") {
      Toggle(
        isOn: Binding(
          get: { wardrobe.style.automatic },
          set: { wardrobe.style.automatic = $0 })
      ) {
        Text(wardrobe.player == .spotify ? "Choose a color for each song" : "Match the album cover")
        if let song = wardrobe.song, wardrobe.style.automatic {
          Text(wardrobe.cover == nil ? "Song palette · " + Style.washes[song.paletteIndex].0 : "From this album cover")
        } else {
          Text(wardrobe.player == .spotify ? "Spotify artwork stays online." : "Songs without a cover get a color of their own.")
        }
      }
      HStack(spacing: 0) {
        ForEach(0..<12, id: \.self) { i in
          let wash = i >= 6 ? i - 6 : nil
          let first = Style.colors[i % 6]
          Swatch(
            first: first.1, last: wash.map { Style.washes[$0].2 } ?? first.1,
            selected: !wardrobe.style.automatic && wardrobe.style.wash == wash
              && wardrobe.style.ink == first.1
          ) {
            var style = wardrobe.style
            style.automatic = false
            style.wash = wash
            style.ink = first.1
            wardrobe.style = style
          }
          .help(wash.map { Style.washes[$0].0 } ?? first.0)
          .accessibilityLabel(wash.map { Style.washes[$0].0 } ?? first.0)
          if i < 11 { Spacer(minLength: 0) }
        }
      }
      .padding(.vertical, 2)
    }
  }

  private var details: some View {
    Section {
      Toggle(
        isOn: Binding(
          get: { wardrobe.style.doodless == true },
          set: { wardrobe.style.doodless = $0 ? true : nil })
      ) {
        Text("Doodless")
        Text("Only the words. The two of them get the day off.")
      }
      LabeledContent {
        HStack(spacing: 8) {
          Slider(
            value: Binding(
              get: { Double(wardrobe.delay) }, set: { wardrobe.delay = Int(($0 / 50).rounded()) * 50 }),
            in: -1500...1500
          ) { editing in
            if !editing { wardrobe.onDelay?(wardrobe.delay) }
          }
          .frame(width: 190)
          .accessibilityLabel("Timing of the lyrics")
          Button("Reset") {
            wardrobe.delay = 0
            wardrobe.onDelay?(0)
          }
          .disabled(wardrobe.delay == 0)
        }
      } label: {
        Text("Timing")
        Text(
          wardrobe.delay == 0
            ? "As it comes"
            : "\(abs(wardrobe.delay)) ms \(wardrobe.delay < 0 ? "earlier" : "later")")
      }
      if wardrobe.player == .apple {
        Toggle(isOn: $wardrobe.embedded) {
          Text("Check my Music library")
          Text("Try timed lyrics saved in your tracks if online matching fails. They stay on this Mac.")
        }
        .onChange(of: wardrobe.embedded) { _, value in wardrobe.onEmbedded?(value) }
      }
      Toggle(
        isOn: Binding(
          get: { wardrobe.extra },
          set: {
            wardrobe.extra = $0
            wardrobe.onExtra?($0)
          })
      ) {
        Text("Also ask LyricsDB")
        Text("Finds more songs with word timing. It gets the title and artist, too.")
      }
      Toggle(
        "Open at login",
        isOn: Binding(get: { wardrobe.login }, set: { wardrobe.openAtLogin($0) }))
    } footer: {
      HStack {
        Text("Lyridoodle \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
        Spacer()
        Link("Website", destination: URL(string: "https://leoii22.com/lyridoodle/")!)
        Link("Report a problem", destination: URL(string: "https://github.com/Leolty/lyridoodle/issues")!)
      }
      .font(.caption).foregroundStyle(.secondary)
    }
  }
}

private struct Chip<Label: View>: View {
  var selected: Bool
  var action: () -> Void
  @ViewBuilder var label: Label
  var body: some View {
    Button(action: action) {
      label.frame(maxWidth: .infinity).frame(height: 36)
        .background(
          RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.045)))
        .overlay(
          RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

private struct Swatch: View {
  var first: Int, last: Int
  var selected: Bool
  var action: () -> Void
  var body: some View {
    Button(action: action) {
      Circle()
        .fill(
          LinearGradient(
            colors: [Color(nsColor: Style.color(first)), Color(nsColor: Style.color(last))],
            startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(Circle().strokeBorder(.black.opacity(0.12)))
        .frame(width: 24, height: 24)
        .padding(4)
        .overlay(Circle().strokeBorder(Color.primary.opacity(selected ? 0.85 : 0), lineWidth: 2))
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

private struct GenreList: View {
  @ObservedObject var wardrobe: Wardrobe
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    VStack(spacing: 0) {
      Form {
        Section("Lettering by genre") {
          ForEach(Style.genres.indices, id: \.self) { i in
            Picker(
              Style.genres[i].name,
              selection: Binding(
                get: { wardrobe.style.mapped(i) },
                set: { face in
                  var style = wardrobe.style
                  var map = style.assignments ?? [:]
                  map[Style.genres[i].name] = face
                  style.assignments = map
                  style.chooseByGenre(true, fallback: face)
                  wardrobe.style = style
                })
            ) {
              ForEach(Typeface.all, id: \.name) { Text($0.name).tag($0.name) }
            }
          }
        }
      }
      .formStyle(.grouped)
      HStack {
        Button("Restore Defaults") { wardrobe.style.assignments = nil }
          .disabled(wardrobe.style.assignments == nil)
        Spacer()
        Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
      }
      .padding(16)
    }
    .frame(width: 380, height: 520)
  }
}

@MainActor final class SettingsWindow: NSObject, NSWindowDelegate {
  let window: NSWindow
  var onClose: (() -> Void)?
  init(_ wardrobe: Wardrobe) {
    window = NSWindow(
      contentRect: NSRect(origin: .zero, size: CGSize(width: PreviewDock.size.width, height: 760)),
      styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered,
      defer: false)
    super.init()
    let room = (NSScreen.main?.visibleFrame.height ?? 900) - 30
    window.title = "Lyridoodle"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isReleasedWhenClosed = false
    window.isMovableByWindowBackground = true
    window.delegate = self
    let content = NSHostingView(rootView: SettingsView(wardrobe: wardrobe))
    content.safeAreaRegions = []
    content.sizingOptions = []
    window.contentView = content
    window.setContentSize(CGSize(width: PreviewDock.size.width, height: min(820, room)))
    window.center()
    window.setFrameAutosaveName("LyridoodleSettings")
  }
  func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func windowWillClose(_ notification: Notification) { onClose?() }
}
