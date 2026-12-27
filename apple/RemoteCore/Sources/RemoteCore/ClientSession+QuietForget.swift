import Foundation

extension ClientSession {
    static let quietGoodbyeSettle: TimeInterval = 0.3

    /// A connection whose only job is to tell a Mac to forget this phone's push token: no picture, no wallpaper, no path probing, and the token is not registered, which the app does on `ready` and this session never reports as a session.
    /// Dials `target`, waits for `ready`, then sends the forget and goodbye like a pressed Disconnect.
    public func forgetPushTokenQuietly(on target: Target, timeout: TimeInterval = 10) async -> PushTokenForgetOutcome {
        lock.withLock { options.makeQuiet() }
        await connect(to: target, timeout: timeout)
        let deadline = Date().addingTimeInterval(timeout)
        while !isReady {
            let finished: Bool
            switch phase {
            case .failed, .disconnected, .confirming: finished = true
            default: finished = Date() >= deadline
            }
            if finished {
                disconnect()
                return .notTold(.couldNotConnect)
            }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return await withCheckedContinuation { continuation in
            disconnectAfterForgettingPushToken(settle: Self.quietGoodbyeSettle) { continuation.resume(returning: $0) }
        }
    }
}
