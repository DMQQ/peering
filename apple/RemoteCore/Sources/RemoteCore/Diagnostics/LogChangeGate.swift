/// Decides whether a value is worth a log line: when it differs from the one last logged, and optionally again after a longest silence so a long steady stretch still shows it was alive.
public struct LogChangeGate<Value: Equatable & Sendable>: Sendable {
    private let repeatingAfter: Duration?
    private var logged: (value: Value, at: ContinuousClock.Instant)?

    public init(repeatingAfter: Duration? = nil) {
        self.repeatingAfter = repeatingAfter
    }

    /// True when `value` should be logged now. The caller logs it; a true answer is remembered as logged.
    public mutating func passes(_ value: Value, at now: ContinuousClock.Instant = .now) -> Bool {
        if let logged, logged.value == value {
            guard let repeatingAfter, now - logged.at >= repeatingAfter else { return false }
        }
        logged = (value, now)
        return true
    }
}
