import Foundation

/// What one move of a LAN session onto the relay came to, for analytics: closed sets and timings, nothing that names a network or a Mac.
public struct HandoverReport: Sendable, Equatable {
    public enum Trigger: String, Sendable {
        /// iOS reported a network change and two pings went unanswered.
        case networkChange
        /// The silence watchdog, with no word from iOS.
        case silence
        /// A direct-path restart on a session with no mover yet.
        case networkRestart
    }

    public enum Outcome: String, Sendable {
        /// The Mac answered, or its pictures arrived, over the relay.
        case followed
        /// The relay path validated but the Mac stayed silent, so the session redials.
        case unanswered
        /// No relay route could be had.
        case noRoute
        /// The session ended some other way before the move settled.
        case sessionEnded
    }

    /// A move under way: what started it, when, and whether a route was ready for it.
    struct Pending: Sendable, Equatable {
        let trigger: Trigger
        let startedAt: TimeInterval
        let usedPreparedRoute: Bool
    }

    public let trigger: Trigger
    public let outcome: Outcome
    public let usedPreparedRoute: Bool
    /// From the start of the move to its outcome.
    public let milliseconds: Int
    /// For ``Outcome/noRoute``: the error's domain and code only, since a message can carry an address.
    public let errorDomain: String?
    public let errorCode: Int?

    init(_ pending: Pending, outcome: Outcome, now: TimeInterval, error: Error? = nil) {
        trigger = pending.trigger
        self.outcome = outcome
        usedPreparedRoute = pending.usedPreparedRoute
        milliseconds = max(0, Int(((now - pending.startedAt) * 1000).rounded()))
        errorDomain = error.map { ($0 as NSError).domain }
        errorCode = error.map { ($0 as NSError).code }
    }

    /// Whether the Mac has shown it followed a move that reached the relay at `movedAt`.
    static func macFollowed(movedAt: TimeInterval?, lastReplyAt: TimeInterval?, lastPictureAt: TimeInterval?) -> Bool {
        guard let movedAt else { return false }
        return (lastReplyAt ?? 0) >= movedAt || (lastPictureAt ?? 0) >= movedAt
    }
}
