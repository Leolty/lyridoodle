import AppKit
import QuartzCore

/// Calls once for every frame that is needed, in step with the display.
///
/// A timer of 48 beats a second on a screen of 60 shows some frames twice and
/// others once, which looks like a stutter in a steady walk.
@MainActor final class Ticker: NSObject {
  private weak var view: NSView?
  private var link: CADisplayLink?
  private var timer: Timer?
  private(set) var rate = 0.0
  /// The argument is when this frame will be seen.
  var tick: ((Double) -> Void)?

  func run(_ rate: Double, in view: NSView?) {
    if self.rate == rate, self.view === view, link != nil || timer != nil { return }
    if let link, self.view === view, rate >= 15 {
      self.rate = rate
      link.preferredFrameRateRange = Self.range(rate)
      return
    }
    stop()
    self.rate = rate
    self.view = view
    if rate >= 15, let view {
      let link = view.displayLink(target: self, selector: #selector(frame))
      link.preferredFrameRateRange = Self.range(rate)
      link.add(to: .main, forMode: .common)
      self.link = link
    } else {
      let timer = Timer(
        timeInterval: 1 / rate, target: self, selector: #selector(beat), userInfo: nil,
        repeats: true)
      timer.tolerance = 0.1 / rate
      RunLoop.main.add(timer, forMode: .common)
      self.timer = timer
    }
  }
  private static func range(_ rate: Double) -> CAFrameRateRange {
    CAFrameRateRange(minimum: Float(min(rate, 30)), maximum: Float(rate), preferred: Float(rate))
  }
  func stop() {
    link?.invalidate()
    link = nil
    timer?.invalidate()
    timer = nil
    rate = 0
  }
  @objc private func frame(_ link: CADisplayLink) { tick?(link.targetTimestamp) }
  @objc private func beat() { tick?(CACurrentMediaTime()) }
}
