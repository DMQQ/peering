import Foundation

/// Which of the Mac's sessions end, once a newcomer is authorised or the relay cuts one off.
public enum SessionEviction {
    public struct Candidate: Equatable, Sendable {
        public let peer: SingleDevicePolicy.Peer
        public let isAuthorized: Bool
        /// A phone's second connection carrying only video belongs to a session; ending it alone would leave that session blind.
        public let isVideoConnection: Bool
        public let arrivedThroughRelay: Bool

        public init(peer: SingleDevicePolicy.Peer, isAuthorized: Bool, isVideoConnection: Bool = false, arrivedThroughRelay: Bool = false) {
            self.peer = peer
            self.isAuthorized = isAuthorized
            self.isVideoConnection = isVideoConnection
            self.arrivedThroughRelay = arrivedThroughRelay
        }
    }

    /// The rivals decided at admission, and the newcomer's own leftover sessions. Indices into `others`, which excludes the newcomer itself.
    public static func endedByNewcomer(_ newcomer: String, evicting: [String], others: [Candidate]) -> [Int] {
        others.indices.filter { index in
            let other = others[index]
            guard other.isAuthorized, !other.isVideoConnection else { return false }
            return evicting.contains(other.peer.clientID) || SingleDevicePolicy.isOwnLeftover(other.peer, of: newcomer)
        }
    }

    /// A phone pings every second, so this much silence means it is not being heard, not that it is idle.
    public static let relayCutQuietFor: TimeInterval = 2

    /// The relay does not say which session it ended, so only relayed sessions quiet for a few seconds end; waiting out the silence limit left the Mac looking connected to nobody.
    public static func endedByRelayCut(_ candidate: Candidate) -> Bool {
        candidate.isAuthorized && candidate.arrivedThroughRelay && candidate.peer.silence > relayCutQuietFor
    }
}
