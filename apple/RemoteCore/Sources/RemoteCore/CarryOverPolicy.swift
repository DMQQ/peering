import Foundation

/// When a QUIC session that began on the LAN is moved onto the relay, and how long a move in progress shields it from the liveness checks.
public enum CarryOverPolicy {
    /// Pings go every second, so a healthy link already shows up to a second of silence before each pong: this is one missed answer and half of the next.
    public static let silenceBeforeCarrying: TimeInterval = 1.5
    /// After iOS reports a network change, the wait for each of two pings a LAN Mac (a few milliseconds away) leaves unanswered before the Wi-Fi is taken as gone, often while iOS still calls it active. Two, because one late pong is a lost packet or a keyframe ahead of it.
    public static let answerAfterNetworkChange: TimeInterval = 0.5
    /// The relay allocation asked for, the route bound and validated through Helsinki: a few round trips, plus the signalling request when no route was prepared.
    public static let moveWindow: TimeInterval = 6
    /// A prepared allocation must be used within the Mac's 30 s relay arrival window, with margin for the move itself.
    public static let preparedRouteLifetime: TimeInterval = 20
    /// From the moment the moved path validates, when a ping goes at once: several relay round trips with no reply is a move the Mac did not follow, and a fresh relay dial (well under a second) beats waiting out the session's silence limit.
    public static let answerAfterMove: TimeInterval = 1.2
    /// The same wait after a move from the relay onto a direct path, a little longer because the first ping can be lost in the switch and a mobile round trip is slow. On 2026-12-14 the Mac stopped answering the control channel after such a move while its route kept answering, and the phone waited out the 8 s picture ceiling before redialling.
    public static let answerAfterDirectMove: TimeInterval = 2.0

    public enum SilentCheck: Equatable, Sendable {
        case fail
        /// Carry the session over, or let the move in progress finish, then ask once more.
        case waitForMove
    }

    /// Whether this silence should start a carry-over: only for a QUIC LAN session the relay may take, and not twice.
    public static func shouldCarry(canCarry: Bool, moveStartedAt: TimeInterval?, silentFor: TimeInterval?, now: TimeInterval) -> Bool {
        guard canCarry, !isMoving(startedAt: moveStartedAt, now: now), let silentFor else { return false }
        return silentFor >= silenceBeforeCarrying
    }

    /// A check that went unanswered. A session the relay can carry, or one already being moved, gets one more window; a second silence fails it.
    public static func afterSilentCheck(canCarry: Bool, moveStartedAt: TimeInterval?, alreadyWaited: Bool, now: TimeInterval) -> SilentCheck {
        guard !alreadyWaited else { return .fail }
        return canCarry || isMoving(startedAt: moveStartedAt, now: now) ? .waitForMove : .fail
    }

    public static func isMoving(startedAt: TimeInterval?, now: TimeInterval) -> Bool {
        startedAt.map { now - $0 < moveWindow } ?? false
    }

    /// Whether a carry-over reached the relay but the Mac has not answered since, for long enough to give up on it and redial.
    /// Only a reply counts: a keyframe the Mac had queued before the move can still arrive through the relay while its pongs never do, and a session in that state takes no input either.
    /// The wait runs from `restartedAt` when that is later: time the app spent frozen in the background is not the Mac's silence.
    public static func moveWentUnanswered(movedAt: TimeInterval?, restartedAt: TimeInterval?, lastReplyAt: TimeInterval?, now: TimeInterval, after window: TimeInterval = answerAfterMove) -> Bool {
        guard let movedAt, (lastReplyAt ?? 0) < movedAt else { return false }
        return now - max(movedAt, restartedAt ?? movedAt) >= window
    }

    /// With no mover nothing has been reported and `.relay`, the default, stands: left so, a move looked like no change and the unanswered-move check never armed.
    static func pathWhenMoveStarts(reported: PathKind, dialled: PathKind, hasMover: Bool) -> PathKind {
        hasMover ? reported : dialled
    }

    /// The screen says so as the move starts: the silence check restarts with the move, so it would report a stall only well after the network went. A route renewal inside a move is not a new move.
    public static func raisesStallAsMoveStarts(isReportedMove: Bool, alreadyStalled: Bool) -> Bool {
        isReportedMove && !alreadyStalled
    }

    public static func isFresh(preparedAt: TimeInterval, now: TimeInterval) -> Bool {
        now - preparedAt < preparedRouteLifetime
    }
}
