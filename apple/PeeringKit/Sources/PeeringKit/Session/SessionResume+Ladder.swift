import Foundation

extension SessionResume {
    /// The waits between redials of one Mac, and the bounds on a run of them.
    public struct Ladder: Sendable, Equatable {
        /// For a connection that has not been ready. Spread out: the usual cause is a sleeping Mac or a brief network loss, and five attempts over about forty seconds cover a Wi-Fi roam and a Mac waking.
        public var firstConnectionDelays: [Duration]
        /// For a session that had been ready. A resume is silent, so the first rung is nearly immediate, and the run is long enough to outlast the Mac app restarting.
        public var resumeDelays: [Duration]
        /// A rung is a wait plus a dial that can take ten seconds to fail, so the count alone does not bound a run. This does, also for a dial that never answers.
        public var window: TimeInterval
        /// How long a Mac that was given up on is still watched for.
        public var comebackWindow: TimeInterval
        /// How often a Mac that was given up on is dialled once while ``comebackWindow`` lasts.
        public var comebackPollInterval: Duration

        public static let standard = Ladder(
            firstConnectionDelays: [.seconds(1), .seconds(2), .seconds(5), .seconds(10), .seconds(20)],
            resumeDelays: [
                .milliseconds(250), .milliseconds(750), .seconds(2), .seconds(4), .seconds(7), .seconds(10), .seconds(15), .seconds(20),
            ],
            window: 90,
            comebackWindow: 180,
            comebackPollInterval: .seconds(6)
        )

        /// The wait before the next redial, or nil when the ladder has run out. The two ladders share the counter, so the shorter simply runs out sooner.
        public func delay(afterAttempts attempt: Int, hasBeenReady: Bool) -> Duration? {
            let delays = hasBeenReady ? resumeDelays : firstConnectionDelays
            return delays.indices.contains(attempt) ? delays[attempt] : nil
        }

        public func isWithinComebackWindow(since gaveUpAt: ContinuousClock.Instant, now: ContinuousClock.Instant) -> Bool {
            now - gaveUpAt < .seconds(comebackWindow)
        }
    }
}
