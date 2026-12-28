/// When the app asks for permission to send notifications: once it has something a notification would tell, and never while a connecting or reconnecting screen covers the app.
public struct NotificationAsk: Equatable, Sendable {
    private var hasSomethingToTell = false
    private var hasAsked = false

    public init() {}

    /// The question is owed and has not been put, so whoever holds this watches for the moment it can be.
    public var isOwed: Bool { hasSomethingToTell && !hasAsked }

    /// A terminal or an agent is waiting for an answer, or a banner about a session had to go unsent.
    public mutating func somethingToTell() {
        hasSomethingToTell = true
    }

    /// Whether to put the question now. True once: the system shows its alert a single time, and the answer is read from Settings after that.
    public mutating func take(isAppInFront: Bool, isCoverUp: Bool) -> Bool {
        guard isOwed, isAppInFront, !isCoverUp else { return false }
        hasAsked = true
        return true
    }
}
