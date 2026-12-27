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
        /// Pictures delivered so far, for judging whether one has arrived since the indicator went up; nil when that is not known.
        public var framesDelivered: Int?
        /// A connection being opened has its own screen up, which already says the session is on its way.
        public var isCoveredBySequence: Bool
        /// The session shows the Mac's screen and its connection has drawn no picture of its own, so what is on screen is the last frame of the connection before it.
        public var awaitsFirstPicture: Bool

        public init(isReady: Bool, isStalled: Bool, isBeingPutBack: Bool, canMoveToRelay: Bool, attempt: Int, overRelay: Bool?, lastAnswerAt: ContinuousClock.Instant?, framesDelivered: Int? = nil, isCoveredBySequence: Bool = false, awaitsFirstPicture: Bool = false) {
            self.isReady = isReady
            self.isStalled = isStalled
            self.isBeingPutBack = isBeingPutBack
            self.canMoveToRelay = canMoveToRelay
            self.attempt = attempt
            self.overRelay = overRelay
            self.lastAnswerAt = lastAnswerAt
            self.framesDelivered = framesDelivered
            self.isCoveredBySequence = isCoveredBySequence
            self.awaitsFirstPicture = awaitsFirstPicture
        }
    }

    /// Pongs come every second, so this is long enough to see the stall come back and short enough not to hold a working picture behind a card. Halved from 600 ms because the card was outlasting the recovery it announced.
    public static let healthyHold: Duration = .milliseconds(300)

    /// How long a link that answers but shows no picture is waited on before the indicator comes down anyway: a still screen sends nothing until it is asked. Only for a connection that has drawn a picture of its own, see ``Signals/awaitsFirstPicture``.
    public static let pictureWait: Duration = .seconds(4)

    public private(set) var stage: Stage?
    private var framesAtRaise: Int?
    private var raisedAt: ContinuousClock.Instant?
    private var healthySince: ContinuousClock.Instant?

    public init() {}

    /// - Returns: when to call again to let the indicator come down, or nil when nothing is pending.
    public mutating func update(_ signals: Signals, now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        // Left up behind the connecting sequence, the indicator outlived it by its healthy hold and showed the card over a link that was already up.
        if signals.isCoveredBySequence {
            clear()
            return nil
        }
        if signals.isBeingPutBack {
            raise(.redialling(attempt: signals.attempt, overRelay: signals.overRelay), signals: signals, now: now)
            return nil
        }
        if signals.isReady, signals.isStalled {
            raise(signals.canMoveToRelay ? .movingToRelay : .waitingForMac, signals: signals, now: now)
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
        // What is on screen is an earlier connection's last frame, so no wait may uncover it: only this connection's own picture does, and its arrival is what prompts the next look. Told as the redial it is the end of, whatever raised the indicator.
        if signals.awaitsFirstPicture {
            if case .redialling = stage {} else { stage = .redialling(attempt: signals.attempt, overRelay: signals.overRelay) }
            return nil
        }
        // An answer with no picture behind it is not recovery either: a move onto the relay answered pings while the picture stayed dead, the indicator came down, and went up again seconds later.
        let pictureBack = Self.pictureReturned(now: signals.framesDelivered, atRaise: framesAtRaise)
        guard pictureBack || now - since >= Self.pictureWait else { return since + Self.pictureWait }
        clear()
        return nil
    }

    /// A session the app put back on its own that is ready before anything has been drawn: nothing stalled and nothing is being dialled, yet the person is still waiting for the picture, so the indicator tells the rest of it.
    public mutating func raiseAwaitingPicture(_ signals: Signals, now: ContinuousClock.Instant) {
        raise(.redialling(attempt: signals.attempt, overRelay: signals.overRelay), signals: signals, now: now)
    }

    /// Unknown counts on either side read as a picture having returned, so a caller that cannot count pictures is not held.
    private static func pictureReturned(now: Int?, atRaise: Int?) -> Bool {
        guard let now, let atRaise else { return true }
        return now > atRaise
    }

    private mutating func raise(_ next: Stage, signals: Signals, now: ContinuousClock.Instant) {
        if stage == nil {
            raisedAt = now
            framesAtRaise = signals.framesDelivered
        }
        stage = next
        healthySince = nil
    }

    private mutating func clear() {
        stage = nil
        raisedAt = nil
        framesAtRaise = nil
        healthySince = nil
    }
}
