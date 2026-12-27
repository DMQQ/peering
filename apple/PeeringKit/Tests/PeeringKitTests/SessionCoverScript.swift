import RemoteCore

@testable import PeeringKit

/// One session surface living through a run of looks, noting every screen it put up, for the suites that script an episode.
struct SessionCoverScript {
    static let dropped = ClientSession.Phase.failed("The Mac stopped answering.")

    var cover = SessionCover()
    var recovery = LinkRecoveryIndicator()
    private(set) var screensSeen: [SessionCover.Screen] = []
    private let start = ContinuousClock.now

    func instant(_ seconds: Double) -> ContinuousClock.Instant { start + .milliseconds(Int(seconds * 1000)) }

    @discardableResult
    mutating func look(_ facts: Facts, at seconds: Double) -> ContinuousClock.Instant? {
        let recheck = cover.update(facts.resolved(by: self), recovery: &recovery, now: instant(seconds))
        if let screen = cover.screen, screensSeen.last != screen { screensSeen.append(screen) }
        return recheck
    }

    /// The facts of one look, with the Mac's last answer in seconds from the start of the script.
    struct Facts {
        var facts: SessionCover.Facts
        var answeredAt: Double?

        func resolved(by script: SessionCoverScript) -> SessionCover.Facts {
            var facts = facts
            facts.lastAnswerAt = answeredAt.map(script.instant)
            return facts
        }

        static func facts(
            _ phase: ClientSession.Phase = .ready, dialling: Bool = false, putBack: Bool = false, comingBack: Bool = false,
            returning: Bool = false, underConnecting: Bool = false, underRelaunch: Bool = false, inFront: Bool = true,
            frames: Int = 5, noPicture: Bool = false, stalled: Bool = false, canMove: Bool = false, attempt: Int = 0,
            overRelay: Bool? = nil, answeredAt: Double? = nil, connection: ObjectIdentifier? = nil, described: Bool = true,
            showsPicture: Bool = true
        ) -> Facts {
            Facts(
                facts: SessionCover.Facts(
                    phase: phase, isDialling: dialling, isBeingPutBack: putBack, isComingBack: comingBack,
                    isReturningFromBackground: returning, isUnderConnectingScreen: underConnecting,
                    isUnderRelaunchCover: underRelaunch, isInFront: inFront, framesArrived: frames, drawsNoPicture: noPicture,
                    isStalled: stalled, canMoveToRelay: canMove, attempt: attempt, overRelay: overRelay, lastAnswerAt: nil,
                    connection: connection, isStreamDescribed: described, showsPicture: showsPicture
                ),
                answeredAt: answeredAt
            )
        }
    }
}
