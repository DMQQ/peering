import Foundation

/// Where a connection was when it failed, from a closed set: the failure reason says what went wrong and this says how far the session had got.
public enum ConnectStage: String, Sendable, CaseIterable, Comparable {
    case resolving, connecting, tls, handshake, pairing, ready, streaming, video

    private var order: Int {
        switch self {
        case .resolving: 0
        case .connecting: 1
        case .tls: 2
        case .handshake: 3
        case .pairing: 4
        case .ready: 5
        case .streaming: 6
        case .video: 7
        }
    }

    public static func < (lhs: ConnectStage, rhs: ConnectStage) -> Bool { lhs.order < rhs.order }

    /// `tracked` is the last stage the session entered. A lost picture is the video stage whatever the control channel was doing.
    public static func atFailure(tracked: ConnectStage, reason: ClientSession.FailureReason) -> ConnectStage {
        reason == .videoLost ? .video : tracked
    }
}
