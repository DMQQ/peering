import Foundation

/// Whether the session shows that it is reconnecting, and what it says while it does. It goes up at the first stall or redial and comes down only once the Mac has answered since and the link has stayed healthy for a moment, so a move onto the relay reads as one reconnect rather than a pill that comes and goes.
public struct LinkRecoveryIndicator: Equatable, Sendable {
    public enum Stage: Equatable, Sendable {
        /// The LAN went quiet and the session is being moved onto the relay.
        case movingToRelay
        /// The connection is up but the Mac has not answered yet.
        case waitingForMac
        /// The session ended and a new one is being dialled.
        case redialling(attempt: Int, overRelay: Bool?)
    }

    public struct Signals: Equatable, Sendable {
        public var isReady: Bool
        public var isStalled: Bool
        public var isBeingPutBack: Bool
        public var canMoveToRelay: Bool
        public var attempt: Int
        public var overRelay: Bool?
        public var lastAnswerAt: ContinuousClock.Instant?

        public init(isReady: Bool, isStalled: Bool, isBeingPutBack: Bool, canMoveToRelay: Bool, attempt: Int, overRelay: Bool?, lastAnswerAt: ContinuousClock.Instant?) {
            self.isReady = isReady
            self.isStalled = isStalled
            self.isBeingPutBack = isBeingPutBack
            self.canMoveToRelay = canMoveToRelay
            self.attempt = attempt
            self.overRelay = overRelay
            self.lastAnswerAt = lastAnswerAt
        }
    }

    /// Pongs come every second, so this is long enough to see the stall come back and short enough not to hold a working picture behind a card.
    public static let healthyHold: Duration = .milliseconds(600)

    public private(set) var stage: Stage?
    private var raisedAt: ContinuousClock.Instant?
    private var healthySince: ContinuousClock.Instant?

    public init() {}

    /// - Returns: when to call again to let the indicator come down, or nil when nothing is pending.
    public mutating func update(_ signals: Signals, now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        if signals.isBeingPutBack {
            raise(.redialling(attempt: signals.attempt, overRelay: signals.overRelay), now: now)
            return nil
        }
        if signals.isReady, signals.isStalled {
            raise(signals.canMoveToRelay ? .movingToRelay : .waitingForMac, now: now)
            return nil
        }
        guard stage != nil, let raisedAt else { return nil }
        // Neither ready nor coming back: the session ended, and the failure screen speaks for it.
        guard signals.isReady else {
            clear()
            return nil
        }
        // A picture alone is not recovery: a keyframe queued before the move can arrive while the Mac answers nothing.
        guard let answer = signals.lastAnswerAt, answer > raisedAt else {
            healthySince = nil
            if case .redialling = stage {} else { stage = .waitingForMac }
            return nil
        }
        let since = healthySince ?? now
        healthySince = since
        guard now - since >= Self.healthyHold else { return since + Self.healthyHold }
        clear()
        return nil
    }

    private mutating func raise(_ next: Stage, now: ContinuousClock.Instant) {
        if stage == nil { raisedAt = now }
        stage = next
        healthySince = nil
    }

    private mutating func clear() {
        stage = nil
        raisedAt = nil
        healthySince = nil
    }
}
