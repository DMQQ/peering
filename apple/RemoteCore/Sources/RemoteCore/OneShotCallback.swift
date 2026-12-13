/// A callback that runs at most once and lets go of what it captured when it does. For a closure that must hold its
/// owner strongly (to report an end after the owner has left every table): kept after it ran, owner and closure hold
/// each other and neither is ever freed.
public struct OneShotCallback: Sendable {
    private var action: (@Sendable () -> Void)?

    public init(_ action: (@Sendable () -> Void)? = nil) {
        self.action = action
    }

    /// Whether a call is still due.
    public var isArmed: Bool { action != nil }

    /// Runs the callback if it has not run, and releases it first, so a callback that ends its owner cannot run twice.
    public mutating func fire() {
        guard let action else { return }
        self.action = nil
        action()
    }
}
