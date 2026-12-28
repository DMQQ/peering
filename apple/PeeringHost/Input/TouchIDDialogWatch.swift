import Foundation
import PeeringKit

/// Looks for the Touch ID dialog a few times a second while a phone types, so that no key waits for the window list. When nobody types it looks at nothing; the first key after that looks once itself.
///
/// `@unchecked Sendable`: every mutable property is touched only on `queue`, the input queue.
final class TouchIDDialogWatch: @unchecked Sendable {
    private let queue: DispatchQueue
    private let lookQueue = DispatchQueue(label: "pl.dmq.peering.host.input.touch-id-watch", qos: .utility)
    private var sight = TouchIDDialogSight()
    private var timer: DispatchSourceTimer?

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    /// The dialog a key being typed now has to wait for, nil when there is none or its button was pressed already.
    func dialogForTyping() -> TouchIDDialog? {
        let now = ContinuousClock.now
        sight.typed(at: now)
        startLooking()
        if sight.answer(at: now) == .stale {
            sight.saw(TouchIDPromptAdvance.dialogOnScreen(), at: now)
        }
        guard case .unadvanced(let dialog) = sight.answer(at: now) else { return nil }
        return dialog
    }

    func advancing(_ dialog: TouchIDDialog) {
        sight.advancing(dialog)
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    private func startLooking() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: lookQueue)
        let interval = DispatchTimeInterval.milliseconds(TouchIDDialogSight.lookIntervalMilliseconds)
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(50))
        timer.setEventHandler { [weak self] in
            let lookedAt = ContinuousClock.now
            let dialog = TouchIDPromptAdvance.dialogOnScreen()
            self?.queue.async { [weak self] in self?.saw(dialog, at: lookedAt) }
        }
        timer.resume()
        self.timer = timer
    }

    private func saw(_ dialog: TouchIDDialog?, at time: ContinuousClock.Instant) {
        sight.saw(dialog, at: time)
        if !sight.isWorthWatching(at: .now) { stop() }
    }
}
