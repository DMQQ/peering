import Foundation

/// When a QUIC session that began on the LAN is moved onto the relay, and how long a move in progress shields it from the liveness checks.
public enum CarryOverPolicy {
    /// Pings go every second and a LAN round trip is a few milliseconds, so this much silence is a network that has gone, often while iOS still calls the Wi-Fi active.
    public static let silenceBeforeCarrying: TimeInterval = 2
    /// The relay allocation asked for, the route bound and validated through Helsinki: a few round trips, plus the signalling request when no route was prepared.
    public static let moveWindow: TimeInterval = 6
    /// A prepared allocation must be used within the Mac's 30 s relay arrival window, with margin for the move itself.
    public static let preparedRouteLifetime: TimeInterval = 20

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

    public static func isFresh(preparedAt: TimeInterval, now: TimeInterval) -> Bool {
        now - preparedAt < preparedRouteLifetime
    }
}
