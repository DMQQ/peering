/// How far a dial has got, as far as the session can actually observe it.
public enum SSHConnectStage: Int, Sendable, Comparable {
    case reaching
    case signingIn
    case openingShell

    public static func < (left: Self, right: Self) -> Bool { left.rawValue < right.rawValue }

    public func advanced(by event: SSHSessionEvent) -> SSHConnectStage {
        switch event {
        case .hostKeyAccepted: return max(self, .signingIn)
        case .connected: return .openingShell
        case .output, .outputDropped, .failed, .closed: return self
        }
    }
}
