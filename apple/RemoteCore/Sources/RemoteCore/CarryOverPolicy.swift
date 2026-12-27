import Foundation

/// When a QUIC session that began on the LAN is moved onto the relay, and how long a move in progress shields it from the liveness checks.
public enum CarryOverPolicy {
    /// Pings go every second, so a healthy link already shows up to a second of silence before each pong: this is one missed answer and half of the next. The least any path is given, and all a path with a LAN's round trip gets.
    public static let silenceBeforeCarrying: TimeInterval = 1.5
    /// The most any path is given, so a dead one is left well inside the session's own limit of six seconds.
    public static let longestSilenceBeforeCarrying: TimeInterval = 4
    /// From the session becoming ready: the Mac is starting its capture and the path has measured nothing yet, so late answers say little and only a path that delivers no packet at all is left.
    public static let settlingGrace: TimeInterval = 5

    /// How long a path whose answers take `roundTrip` may leave pings unanswered: the second between two pings and four round trips, which is one lost ping and its retransmission. Trap: the LAN's 1.5 s, applied to a tailnet path on cellular, carried a session onto the relay 1.5 s after it connected (2026-12-27).
    public static func silenceBeforeCarrying(roundTrip: TimeInterval?) -> TimeInterval {
        guard let roundTrip else { return silenceBeforeCarrying }
        return min(longestSilenceBeforeCarrying, max(silenceBeforeCarrying, 1 + 4 * roundTrip))
    }

    /// What the path itself says, where the transport counts its packets. Everything nil is a session judged by its pongs alone.
    public struct PathEvidence: Equatable, Sendable {
        /// Since a packet of any kind last arrived on the connection.
        public var transportQuietFor: TimeInterval?
        public var roundTrip: TimeInterval?
        /// Since the session became ready.
        public var settledFor: TimeInterval?

        public init(transportQuietFor: TimeInterval? = nil, roundTrip: TimeInterval? = nil, settledFor: TimeInterval? = nil) {
            self.transportQuietFor = transportQuietFor
            self.roundTrip = roundTrip
            self.settledFor = settledFor
        }
    }

    public enum CarryReason: Equatable, Sendable {
        /// Nothing arrives on the path at all.
        case gone
        /// Packets arrive but pings have gone unanswered for as long as any path is given.
        case slow
    }
    /// After iOS reports a network change, the wait for each of two pings a LAN Mac (a few milliseconds away) leaves unanswered before the Wi-Fi is taken as gone, often while iOS still calls it active. Two, because one late pong is a lost packet or a keyframe ahead of it.
    public static let answerAfterNetworkChange: TimeInterval = 0.5

    /// The same wait on a path that is not a few milliseconds away: the session's own answer grace for its round trip, never under the LAN's figure.
    public static func answerAfterNetworkChange(roundTripMilliseconds: Double?) -> TimeInterval {
        max(answerAfterNetworkChange, roundTripMilliseconds.map { ClientSession.answerGrace(roundTripMilliseconds: $0) } ?? 0)
    }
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

    /// Whether this silence should start a carry-over: only for a QUIC session the relay may take, and not twice.
    public static func shouldCarry(canCarry: Bool, moveStartedAt: TimeInterval?, silentFor: TimeInterval?, now: TimeInterval, evidence: PathEvidence = PathEvidence()) -> Bool {
        guard canCarry, !isMoving(startedAt: moveStartedAt, now: now) else { return false }
        return carryReason(silentFor: silentFor, evidence: evidence) != nil
    }

    /// Why a path that has left pings unanswered for `silentFor` is given up, or nil while it is kept. A path that still delivers packets is slow, not gone: it is kept through the settling grace and, after it, until the longest wait any path gets.
    public static func carryReason(silentFor: TimeInterval?, evidence: PathEvidence) -> CarryReason? {
        let allowed = silenceBeforeCarrying(roundTrip: evidence.roundTrip)
        guard let silentFor, silentFor >= allowed else { return nil }
        guard let transportQuietFor = evidence.transportQuietFor, transportQuietFor < allowed else { return .gone }
        if let settledFor = evidence.settledFor, settledFor < settlingGrace { return nil }
        return silentFor >= longestSilenceBeforeCarrying ? .slow : nil
    }

    /// A check that went unanswered. A session the relay can carry, or one already being moved, gets one more window; a second silence fails it.
    public static func afterSilentCheck(canCarry: Bool, moveStartedAt: TimeInterval?, alreadyWaited: Bool, now: TimeInterval) -> SilentCheck {
        guard !alreadyWaited else { return .fail }
        return canCarry || isMoving(startedAt: moveStartedAt, now: now) ? .waitForMove : .fail
    }

    public static func isMoving(startedAt: TimeInterval?, now: TimeInterval) -> Bool {
        startedAt.map { now - $0 < moveWindow } ?? false
    }

    /// However slow the path, and however many packets it delivers: four pings unanswered after a move is a control channel that the move left stuck, which only a redial has cured (2026-12-08, 12-09, 12-14).
    public static let longestAnswerAfterMove: TimeInterval = 4

    /// The wait for the first reply after a move on a path whose answers take `roundTrip`: the next ping leaves within a second and its answer takes a round trip, doubled for a path that has measured little. Never under `floor`.
    public static func answerWindow(after floor: TimeInterval, roundTrip: TimeInterval?) -> TimeInterval {
        guard let roundTrip else { return floor }
        return min(longestAnswerAfterMove, max(floor, 1 + 2 * roundTrip))
    }

    /// Whether a move landed but the Mac has not answered since, for long enough to give up on it and redial.
    /// Only a reply counts as an answer, one since `beganAt` when the move was the last of several: a keyframe the Mac had queued before the move can still arrive through the relay while its pongs never do, and a session in that state takes no input either.
    /// Packets still arriving at the end of the wait are a path that works and answers late, so the wait runs on to ``longestAnswerAfterMove``.
    /// The wait runs from `restartedAt` when that is later: time the app spent frozen in the background is not the Mac's silence.
    public static func moveWentUnanswered(
        movedAt: TimeInterval?, restartedAt: TimeInterval?, lastReplyAt: TimeInterval?, now: TimeInterval,
        after floor: TimeInterval = answerAfterMove, beganAt: TimeInterval? = nil, evidence: PathEvidence = PathEvidence()
    ) -> Bool {
        guard let movedAt, (lastReplyAt ?? 0) < (beganAt ?? movedAt) else { return false }
        let waited = now - max(movedAt, restartedAt ?? movedAt)
        let window = answerWindow(after: floor, roundTrip: evidence.roundTrip)
        guard waited >= window else { return false }
        guard let transportQuietFor = evidence.transportQuietFor, transportQuietFor < window else { return true }
        return waited >= longestAnswerAfterMove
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
