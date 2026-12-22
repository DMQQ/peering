import QuartzCore
import UIKit

/// Calls a step once a screen refresh for as long as it says there is more to do. A display link rather than a sleeping task: a task sleeps for at least what it is asked and drifts, and a pan stepped that way stuttered while frames were decoding.
@MainActor
final class PictureClock: NSObject {
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var step: ((Double) -> Bool)?

    /// Starts the clock if it is not running; `step` replaces the one running, so a move in progress is steered rather than doubled.
    func run(_ step: @escaping (Double) -> Bool) {
        self.step = step
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(fire(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        lastTimestamp = CACurrentMediaTime()
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        step = nil
    }

    @objc private func fire(_ link: CADisplayLink) {
        // A long frame is capped: a spring stepped a whole second at once would look like a jump.
        let elapsed = min(link.timestamp - lastTimestamp, 1.0 / 20)
        lastTimestamp = link.timestamp
        guard let step, step(elapsed) else {
            stop()
            return
        }
    }
}
