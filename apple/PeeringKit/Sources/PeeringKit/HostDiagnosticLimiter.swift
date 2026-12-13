import Foundation

/// Lets each kind of diagnostic event through a few times a minute, so a capture that fails in a loop reports the loop without sending thousands of copies.
public struct HostDiagnosticLimiter<Event: Hashable & Sendable>: Sendable {
    public static var window: Duration { .seconds(60) }

    /// Enough for a burst of attaches and redials inside one minute to be seen whole.
    public static var defaultPerWindow: Int { 12 }

    private struct Budget {
        var windowStart: ContinuousClock.Instant
        var sent = 0
        var held = 0
    }

    private let perWindow: Int
    private var budgets: [Event: Budget] = [:]

    public init(perWindow: Int = defaultPerWindow) {
        self.perWindow = max(perWindow, 1)
    }

    /// The number of events held back since the last one sent, or `nil` when this one is held back too.
    public mutating func admit(_ event: Event, at now: ContinuousClock.Instant) -> Int? {
        var budget = budgets[event] ?? Budget(windowStart: now)
        if now - budget.windowStart >= Self.window {
            budget.windowStart = now
            budget.sent = 0
        }
        defer { budgets[event] = budget }
        guard budget.sent < perWindow else {
            budget.held += 1
            return nil
        }
        let held = budget.held
        budget.sent += 1
        budget.held = 0
        return held
    }
}
