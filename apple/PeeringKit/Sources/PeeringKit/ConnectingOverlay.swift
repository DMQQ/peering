/// How the connecting overlay stands once a leave of it has ended. A leave is the fade into the session or the return into the Mac's card, and either can be called off part way.
public struct ConnectingOverlay: Equatable, Sendable {
    public var isShown: Bool
    public var isFading: Bool
    public var isReturning: Bool

    public enum LeaveEnd: Equatable, Sendable {
        case finished
        /// Called off by a failure to show or by a new connection, with no other leave begun since.
        case calledOff
        /// Another leave was begun, and finishing is its job.
        case replaced
    }

    public init(isShown: Bool, isFading: Bool, isReturning: Bool) {
        self.isShown = isShown
        self.isFading = isFading
        self.isReturning = isReturning
    }

    public static func leaveEnd(ranItsLength: Bool, anotherLeaveBegan: Bool) -> LeaveEnd {
        if ranItsLength { return .finished }
        return anotherLeaveBegan ? .replaced : .calledOff
    }

    public func after(_ end: LeaveEnd) -> ConnectingOverlay {
        switch end {
        case .finished: ConnectingOverlay(isShown: false, isFading: false, isReturning: false)
        // Trap: left as it was, a leave called off in its last moment stayed half gone: a copy of the Mac's card (or nothing visible) over home that took no taps and that nothing removed.
        case .calledOff: ConnectingOverlay(isShown: isShown, isFading: false, isReturning: false)
        case .replaced: self
        }
    }
}
