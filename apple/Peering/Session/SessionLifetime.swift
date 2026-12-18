import Foundation
import os

/// Owned by each `MacSession`, so a resume that leaves the old session alive shows in the exported log as a count that only climbs. A session that is never released keeps its timers and tasks running next to the new one.
nonisolated final class SessionLifetime: Sendable {
    private nonisolated static let alive = OSAllocatedUnfairLock(initialState: 0)

    private nonisolated static let log = Logger(subsystem: "pl.dmq.peering", category: "session")

    init() {
        let count = Self.alive.withLock { count -> Int in
            count += 1
            return count
        }
        Self.log.notice("session created, \(count, privacy: .public) alive")
    }

    deinit {
        let count = Self.alive.withLock { count -> Int in
            count -= 1
            return count
        }
        Self.log.notice("session released, \(count, privacy: .public) alive")
    }
}
