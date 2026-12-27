import Foundation
import os

/// Owned by each `MacSession`, so a resume that leaves the old session alive shows in the exported log as a count that only climbs. A session that is never released keeps its timers and tasks running next to the new one.
nonisolated final class SessionLifetime: Sendable {
    private nonisolated static let alive = OSAllocatedUnfairLock(initialState: 0)

    private nonisolated static let log = Logger(subsystem: "pl.dmq.peering", category: "session")

    /// Four characters that stand for this object in every line it logs. A redial builds a new object for the same Mac, and for a moment two are alive: without it their lines cannot be told apart.
    let tag = String(format: "%04X", UInt16.random(in: .min ... .max))

    init() {
        let count = Self.alive.withLock { count -> Int in
            count += 1
            return count
        }
        Self.log.notice("session \(self.tag, privacy: .public) created, \(count, privacy: .public) alive")
    }

    deinit {
        let count = Self.alive.withLock { count -> Int in
            count -= 1
            return count
        }
        Self.log.notice("session \(self.tag, privacy: .public) released, \(count, privacy: .public) alive")
    }
}
