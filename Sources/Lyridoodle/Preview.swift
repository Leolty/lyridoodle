import AppKit

/// A neutral surface with just enough of a floor to judge foot contact.
@MainActor final class Preview: NSView {
  var dark: Bool? { didSet { needsDisplay = true } }
  var replay: (() -> Void)?
  var isDark: Bool {
    dark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
  }
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
  override func mouseDown(with event: NSEvent) { replay?() }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
  override func draw(_ dirtyRect: NSRect) {
    // The pets carry their own soft contact shadows. The preview runs
    // edge-to-edge, separated from the controls by one hairline.
    let night = isDark
    Style.color(night ? 0x2F3037 : 0xF2F0EB).setFill()
    bounds.fill()
    Style.color(night ? 0x484951 : 0xDFDCD6).setFill()
    NSRect(x:0,y:0,width:bounds.width,height:1/(window?.backingScaleFactor ?? 2)).fill()
    let title = "Lyridoodle" as NSString
    let attributes:[NSAttributedString.Key:Any] = [
      .font:NSFont.systemFont(ofSize:13,weight:.semibold),
      .foregroundColor:Style.color(night ? 0xF0EEF0:0x393736)]
    title.draw(at:CGPoint(x:floor((bounds.width-title.size(withAttributes:attributes).width)/2),y:bounds.height-30),withAttributes:attributes)
  }
}
