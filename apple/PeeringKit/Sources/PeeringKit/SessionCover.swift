import RemoteCore

/// Which screen covers the session's picture while there is none to look at. One screen tells an episode from its start to its end: a connection being opened has the connecting sequence, and a session coming back (a drop in use, a return to the app after iOS closed it, a relaunch) has the reconnecting screen. Neither ever hands over to the other.
public struct SessionCover: Equatable, Sendable {
    public enum Screen: Equatable, Sendable {
        case connecting
        case reconnecting
    }

    /// What the reconnecting screen tells, with what was settled when it went up.
    public struct Reconnect: Equatable, Sendable {
        public let stage: LinkRecoveryIndicator.Stage
        public let origin: ReconnectChecklist.Origin
        /// Nothing has been drawn this launch, so there is no last picture to keep up through ``SessionCover/grace``.
        public let showsAtOnce: Bool
        /// A redial that is ready with its first picture drawn: only the Mac's next answer is awaited, and a screen that has not shown yet stays down for it.
        public let pictureIsBack: Bool
        /// The relaunch cover is up over this and says "Reconnected" itself, so ending under it plays no finish here.
        public let finishIsToldByCover: Bool
    }

    public struct Facts: Equatable, Sendable {
        public var phase: ClientSession.Phase
        public var isDialling: Bool
        public var isBeingPutBack: Bool
        /// The app dialled this session itself, on a relaunch or a redial, where a connection the person asked for has not.
        public var isComingBack: Bool
        public var isReturningFromBackground: Bool
        /// The app's own connecting screen is up over the session and is telling this as a connection.
        public var isUnderConnectingScreen: Bool
        /// The cover a relaunch opens on is up over the session and is telling this as a reconnect.
        public var isUnderRelaunchCover: Bool
        public var isInFront: Bool
        /// Pictures drawn since the app launched.
        public var framesArrived: Int
        /// The session is in a mode that streams no picture, so there is none to wait for.
        public var drawsNoPicture: Bool
        public var isStalled: Bool
        public var canMoveToRelay: Bool
        public var attempt: Int
        public var overRelay: Bool?
        public var lastAnswerAt: ContinuousClock.Instant?
        /// What the session is connected through, which every dial replaces; nil when there is no session.
        public var connection: ObjectIdentifier?
        /// The Mac has described this connection's stream. See ``ConnectionPicture``.
        public var isStreamDescribed: Bool
        /// False in a mode that keeps the session and stops its picture, where none is coming to wait for.
        public var showsPicture: Bool

        public init(
            phase: ClientSession.Phase, isDialling: Bool, isBeingPutBack: Bool, isComingBack: Bool,
            isReturningFromBackground: Bool, isUnderConnectingScreen: Bool, isUnderRelaunchCover: Bool, isInFront: Bool,
            framesArrived: Int, drawsNoPicture: Bool, isStalled: Bool, canMoveToRelay: Bool, attempt: Int, overRelay: Bool?,
            lastAnswerAt: ContinuousClock.Instant?, connection: ObjectIdentifier? = nil, isStreamDescribed: Bool = false,
            showsPicture: Bool = true
        ) {
            self.phase = phase
            self.isDialling = isDialling
            self.isBeingPutBack = isBeingPutBack
            self.isComingBack = isComingBack
            self.isReturningFromBackground = isReturningFromBackground
            self.isUnderConnectingScreen = isUnderConnectingScreen
            self.isUnderRelaunchCover = isUnderRelaunchCover
            self.isInFront = isInFront
            self.framesArrived = framesArrived
            self.drawsNoPicture = drawsNoPicture
            self.isStalled = isStalled
            self.canMoveToRelay = canMoveToRelay
            self.attempt = attempt
            self.overRelay = overRelay
            self.lastAnswerAt = lastAnswerAt
            self.connection = connection
            self.isStreamDescribed = isStreamDescribed
            self.showsPicture = showsPicture
        }

        public var link: LinkRecoveryIndicator.Signals {
            LinkRecoveryIndicator.Signals(
                isReady: phase == .ready, isStalled: isStalled, isBeingPutBack: isBeingPutBack, canMoveToRelay: canMoveToRelay,
                attempt: attempt, overRelay: overRelay, lastAnswerAt: lastAnswerAt, framesDelivered: framesArrived
            )
        }

        /// A failed attempt that is being retried is the same wait, so only an attempt with nothing behind it is over.
        var isStillComing: Bool { phase.holdsSession || isBeingPutBack || isDialling }

        /// Nothing is coming back any more, so the next thing to go wrong is not the return's.
        public var returnHasEnded: Bool { phase == .ready || !isStillComing }
    }

    /// A reconnect over sooner than this is never shown: a hiccup the link absorbed, or a return to the app that was back within a moment, keeps the last picture up with no screen over it.
    public static let grace: Duration = .milliseconds(450)

    /// How long a connected session may wait for its first picture before its screen says the Mac is still preparing it. A Mac normally sends one within a second of the handshake; a busy one took four to six.
    public static let slowPictureAfter: Duration = .seconds(4)

    /// Set from the moment the reconnecting screen owns the episode, which is before it has waited out ``grace``.
    public private(set) var reconnect: Reconnect?
    /// The picture count when the connecting sequence went up, which it must see beaten before it leaves; nil while it is down.
    private var framesAtConnectingStart: Int?
    private var framesAtReconnectStart = 0
    private var picture = ConnectionPicture()
    /// Each arrival at ready is looked at once, so a screen that has left is not raised again over the same connection.
    private var hasJudgedArrival = false

    public init() {}

    public var screen: Screen? {
        if framesAtConnectingStart != nil { return .connecting }
        return reconnect == nil ? nil : .reconnecting
    }

    /// - Returns: when to call again to let the reconnecting screen come down, or nil when nothing is pending.
    public mutating func update(_ facts: Facts, recovery: inout LinkRecoveryIndicator, now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        let isReady = facts.phase == .ready
        picture.update(connection: facts.connection, isReady: isReady, isDescribed: facts.isStreamDescribed, framesArrived: facts.framesArrived)
        if !isReady { hasJudgedArrival = false }
        if !facts.isStillComing { framesAtConnectingStart = nil }

        let reconnectWasUp = recovery.stage != nil
        // Under the relaunch cover the picture is the end of it here: the cover plays the finish, and a second one under it ran out of step.
        let coverTakesFinish = facts.isUnderRelaunchCover && reconnect != nil && isReady && pictureIsBack(facts)
        var signals = facts.link
        signals.awaitsFirstPicture = facts.showsPicture && !facts.drawsNoPicture && !picture.hasArrived
        signals.isCoveredBySequence = framesAtConnectingStart != nil || facts.isUnderConnectingScreen || coverTakesFinish
        // Before the first picture the placeholder already says the session is on its way.
        if facts.framesArrived == 0, !reconnectWasUp { signals.isStalled = false }
        let recheck = recovery.update(signals, now: now)

        if isReady, !hasJudgedArrival {
            hasJudgedArrival = true
            let nothingIsUp = !reconnectWasUp && recovery.stage == nil && framesAtConnectingStart == nil
            if nothingIsUp, facts.framesArrived == 0, !facts.drawsNoPicture {
                if facts.isComingBack || facts.isUnderRelaunchCover, !facts.isUnderConnectingScreen {
                    recovery.raiseAwaitingPicture(signals, now: now)
                } else {
                    framesAtConnectingStart = facts.framesArrived
                }
            }
        }
        reconnect = recovery.stage.map { told(stage: $0, facts: facts) }
        return recheck
    }

    /// The connecting sequence has played its finish over this connection's first picture.
    public mutating func connectingFinished() {
        framesAtConnectingStart = nil
    }

    /// 0 reaching the Mac, 1 securing, 2 waiting for this connection's picture, 3 the picture has arrived.
    public func connectingStep(phase: ClientSession.Phase, framesArrived: Int) -> Int {
        switch phase {
        case .handshaking: 1
        case .ready: PictureArrival.hasArrived(framesNow: framesArrived, framesAtStart: framesAtConnectingStart) ? 3 : 2
        default: 0
        }
    }

    /// Drawn since the reconnecting screen went up, and by the connection the session is on now: an earlier dial of the same reconnect may have drawn one and dropped.
    private func pictureIsBack(_ facts: Facts) -> Bool {
        facts.framesArrived > framesAtReconnectStart && picture.hasArrived
    }

    /// The origin and the way it appears are settled when the screen goes up and kept, so its steps do not change under the person.
    private mutating func told(stage: LinkRecoveryIndicator.Stage, facts: Facts) -> Reconnect {
        if reconnect == nil { framesAtReconnectStart = facts.framesArrived }
        var isRedial = false
        if case .redialling = stage { isRedial = true }
        // A session that ended while the app was away or closed was not lost in front of anyone.
        let endedUnseen = facts.framesArrived == 0 || !facts.isInFront || facts.isReturningFromBackground
        return Reconnect(
            stage: stage,
            origin: reconnect?.origin ?? (isRedial && endedUnseen ? .reopened : .dropped),
            showsAtOnce: reconnect?.showsAtOnce ?? (facts.framesArrived == 0),
            pictureIsBack: isRedial && facts.phase == .ready && !facts.isStalled && pictureIsBack(facts),
            finishIsToldByCover: facts.isUnderRelaunchCover
        )
    }
}
