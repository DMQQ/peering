import Foundation

/// When the list of sources is read again and sent to the phones: at most once an interval however many things ask, and at once for a change this Mac made itself.
///
/// Pure. The caller holds its own lock around each call, and owns the task that waits and pushes.
public struct CatalogPushSchedule: Sendable, Equatable {
    public struct Push: Sendable, Equatable {
        /// Names this push to ``begin(_:now:)``, so one that was replaced while it waited does nothing.
        public let id: Int
        /// How long to wait before pushing, so a burst of asks cannot become a storm.
        public let wait: TimeInterval
    }

    private let interval: TimeInterval
    private var hasPending = false
    private var pendingIsWaiting = false
    private var issued = 0
    private var lastPushAt: Date?

    public init(interval: TimeInterval) {
        self.interval = interval
    }

    /// The push to schedule, replacing any that is pending, or nil when the pending one already covers this ask.
    /// An immediate ask replaces a push that is still waiting out the interval, and leaves alone one that is about to run.
    public mutating func ask(immediate: Bool, now: Date) -> Push? {
        if hasPending {
            guard immediate, pendingIsWaiting else { return nil }
        }
        let since = lastPushAt.map { now.timeIntervalSince($0) } ?? .infinity
        let wait = immediate ? 0 : max(0, interval - since)
        issued &+= 1
        hasPending = true
        pendingIsWaiting = wait > 0
        return Push(id: issued, wait: wait)
    }

    /// Whether this push is still the one wanted. If so it counts as sent now, and the next ask schedules a new one.
    public mutating func begin(_ id: Int, now: Date) -> Bool {
        guard issued == id else { return false }
        lastPushAt = now
        hasPending = false
        pendingIsWaiting = false
        return true
    }
}
