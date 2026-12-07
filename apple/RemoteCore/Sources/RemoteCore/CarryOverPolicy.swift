import Foundation

/// When a QUIC session that began on the LAN is moved onto the relay, and how long a move in progress shields it from the liveness checks.
public enum CarryOverPolicy {
    /// Pings go every second and a LAN round trip is a few milliseconds, so this much silence is a network that has gone, often while iOS still calls the Wi-Fi active.
    public static let silenceBeforeCarrying: TimeInterval = 1.5
    /// After iOS reports a network change, a ping sent then that a LAN Mac has not answered in this long (a LAN round trip is a few milliseconds) means the Wi-Fi is gone, often while iOS still calls it active.
    public static let answerAfterNetworkChange: TimeInterval = 0.5
    /// The relay allocation asked for, the route bound and validated through Helsinki: a few round trips, plus the signalling request when no route was prepared.
    public static let moveWindow: TimeInterval = 6
    /// A prepared allocation must be used within the Mac's 30 s relay arrival window, with margin for the move itself.
    public static let preparedRouteLifetime: TimeInterval = 20
    /// From the moment the moved path validates. Pings go every second, so two relay round trips with no reply is a move the Mac did not follow, and a fresh relay dial (well under a second) beats waiting out the session's silence limit.
    public static let answerAfterMove: TimeInterval = 2.5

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
    public static func moveWentUnanswered(movedAt: TimeInterval?, lastReplyAt: TimeInterval?, now: TimeInterval) -> Bool {
        guard let movedAt, (lastReplyAt ?? 0) < movedAt else { return false }
        return now - movedAt >= answerAfterMove
    }

    public static func isFresh(preparedAt: TimeInterval, now: TimeInterval) -> Bool {
        now - preparedAt < preparedRouteLifetime
    }
}
