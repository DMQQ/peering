import Foundation

extension ClientSession {
    static let quietGoodbyeSettle: TimeInterval = 0.3

    /// A connection whose only job is to tell a Mac to forget this phone's push token: no picture, no wallpaper, no path probing, and the token is not registered, which the app does on `ready` and this session never reports as a session.
    /// Dials `target`, waits for `ready`, then sends the forget and goodbye like a pressed Disconnect.
    /// - Parameter unpairing: the person forgot this Mac, so it is asked to unpair the phone rather than only to forget its token.
    public func forgetPushTokenQuietly(on target: Target, unpairing: Bool = false, timeout: TimeInterval = 10) async -> PushTokenForgetOutcome {
        // In place before the first look at the phase, so a change between that look and the wait still wakes it.
        let (phaseChanges, watch) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        lock.withLock {
            options.makeQuiet()
            phaseWatch = watch
        }
        await connect(to: target, timeout: timeout)
        // Nothing is thrown but the deadline passing, which is one more way of not becoming ready.
        let becameReady = try? await Deadline.run(seconds: timeout) { await self.quietDialBecomesReady(wokenBy: phaseChanges) }
        lock.withLock { phaseWatch = nil }
        guard becameReady == true else {
            disconnect()
            return .notTold(.couldNotConnect)
        }
        return await withCheckedContinuation { continuation in
            if unpairing {
                disconnectAfterUnpairing(settle: Self.quietGoodbyeSettle) { continuation.resume(returning: $0) }
            } else {
                disconnectAfterForgettingPushToken(settle: Self.quietGoodbyeSettle) { continuation.resume(returning: $0) }
            }
        }
    }

    /// Waits for the dial to come out one way or the other. False for a session that ended and for one that stopped for a code to be compared, which nobody is there to do; also when the wait is cancelled.
    private func quietDialBecomesReady(wokenBy phaseChanges: AsyncStream<Void>) async -> Bool {
        if let outcome = quietDialOutcome { return outcome }
        for await _ in phaseChanges {
            if let outcome = quietDialOutcome { return outcome }
        }
        return false
    }

    /// Nil while the dial is still under way.
    private var quietDialOutcome: Bool? {
        switch phase {
        case .ready: true
        case .failed, .disconnected, .confirming: false
        case .idle, .connecting, .handshaking: nil
        }
    }
}
