import Foundation

/// What each new shell was asked for, held until the Mac says which shell it is.
///
/// A create request names nothing and its answer names only the new shell, so the two are matched by order: the Mac
/// answers one connection's creates in the order they were sent.
public struct TerminalCreateQueue: Equatable, Sendable {
    public struct Intent: Equatable, Sendable {
        /// Sent to the shell as a `cd`, its first line.
        public let directory: String?
        /// Run in the shell once it exists.
        public let command: String?

        public init(directory: String? = nil, command: String? = nil) {
            self.directory = directory
            self.command = command
        }
    }

    private var unanswered: [Intent] = []

    public init() {}

    /// One per create request that left.
    public mutating func sent(_ intent: Intent) {
        unanswered.append(intent)
    }

    /// The intent of the oldest create still unanswered: the Mac made its shell, or said it could not.
    public mutating func answered() -> Intent? {
        unanswered.isEmpty ? nil : unanswered.removeFirst()
    }

    /// The answers were coming on a connection that has ended.
    public mutating func forgetAll() {
        unanswered.removeAll()
    }

    /// Whether a failure is the answer to a create: it names no shell (the Mac made none), or one this phone was never
    /// told of (the Mac made it and could not start it). A failure naming a shell the phone holds is about that shell.
    public static func failureAnswersCreate(naming sessionID: UUID?, known: Set<UUID>) -> Bool {
        guard let sessionID else { return true }
        return !known.contains(sessionID)
    }
}
