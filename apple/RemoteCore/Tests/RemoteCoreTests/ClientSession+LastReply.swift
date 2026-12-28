@testable import RemoteCore

extension ClientSession {
    /// When the Mac last answered a ping, for a test that then waits for the next answer.
    var lastReplyAt: ContinuousClock.Instant? { lock.withLock { liveness.lastReplyAt } }

    /// Whether a pong has arrived since `earlier`, the stamp read before the test asked; nil when none had come by then.
    func hasBeenAnswered(since earlier: ContinuousClock.Instant?) -> Bool {
        guard let latest = lastReplyAt else { return false }
        return earlier.map { latest > $0 } ?? true
    }
}
