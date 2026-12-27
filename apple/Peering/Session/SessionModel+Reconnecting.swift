import PeeringKit

/// Where the session on screen is in its life, for screens that still ask the model. Each is read from that session's lifecycle.
extension SessionModel {
    var isBeingPutBack: Bool { activeSession?.isBeingPutBack ?? false }

    /// A dial the person is told about is in flight, from the moment it is made: on a tailnet the wait before the first phase is the longest part of a connect.
    var isDialling: Bool { activeSession?.lifecycle.isDialling ?? false }

    var reconnectAttempt: Int { activeSession?.reconnectAttempt ?? 0 }
}
