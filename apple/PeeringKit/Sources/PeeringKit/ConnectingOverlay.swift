import RemoteCore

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

    /// Whether a connection on its way in is to be covered. A dial counts before its phase moves: a Tailscale dial races the relay, and its phase can go straight from idle to ready.
    /// `awaitsPicture` holds it past the handshake, since a ready session over a black screen read as not connected.
    public static func covers(phase: ClientSession.Phase, isDialling: Bool, awaitsPicture: Bool) -> Bool {
        switch phase {
        // Trap: before `isDialling`, which stays true while the code is waited for and left the code entry to be typed blind.
        case .confirming: return false
        case .connecting, .handshaking: return true
        case .ready: return awaitsPicture
        case .idle, .failed, .disconnected: return isDialling
        }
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
