public enum SessionPhase: Sendable, Equatable {
    case idle
    case connecting
    case handshaking
    case confirming(code: String)
    case ready
    case failed(String)
    case disconnected

    public var holdsSession: Bool {
        switch self {
        case .connecting, .handshaking, .confirming, .ready: return true
        case .idle, .failed, .disconnected: return false
        }
    }
}
