/// How long a redial may go unanswered before the app stops trying.
public enum ReconnectWindow {
    /// A Mac showing a pairing code has answered: the time is the person's now, and giving up closed the connection while they typed.
    public static func hasPassed(since began: ContinuousClock.Instant?, now: ContinuousClock.Instant, window: Double, isAwaitingCode: Bool) -> Bool {
        guard let began, !isAwaitingCode else { return false }
        return now - began >= .seconds(window)
    }
}
