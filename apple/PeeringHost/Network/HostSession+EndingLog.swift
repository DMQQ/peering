import Foundation
import PeeringKit
import os

extension HostSession {
    /// One line for every connection that ends, with who ended it. Trap: an ending used to show only as "disconnected", the same for a goodbye, a reaped silence and a dropped link, and telling them apart took the phone's log as well.
    /// Connection queue only, like the state it reads.
    func logEnding(_ error: Error?) {
        let ending = ConnectionEnding(
            saidGoodbye: saidGoodbye,
            closedByHost: closedByHost,
            endedForSilence: endedForSilence,
            failedHere: state == .failed,
            transportError: error?.localizedDescription
        )
        let role = isVideoConnection ? "video" : "control"
        let standing = wasAuthorized ? "paired and ready" : "before it was ready"
        let route = arrivedThroughRelay ? "through the relay" : "direct"
        let quiet = String(format: "%.1f", silence)
        sessionLog.notice("""
            connection ended: \(ending.cause, privacy: .public) · \(role, privacy: .public), \(standing, privacy: .public), \
            \(route, privacy: .public), last heard \(quiet, privacy: .public) s ago
            """)
    }
}
