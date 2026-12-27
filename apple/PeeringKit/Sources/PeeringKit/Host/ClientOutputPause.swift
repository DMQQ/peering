/// One of a client's connections, as far as the pause on its output is concerned.
public struct ClientConnectionState: Sendable, Equatable {
    public let clientID: String
    public let isAuthorized: Bool
    /// Holding more than its phone is taking.
    public let isBackedUp: Bool

    public init(clientID: String, isAuthorized: Bool, isBackedUp: Bool) {
        self.clientID = clientID
        self.isAuthorized = isAuthorized
        self.isBackedUp = isBackedUp
    }
}

/// The pause on a client's shells and chats is kept per client, while back pressure is reported per connection. This is where the two meet.
public enum ClientOutputPause {
    public enum AfterConnectionEnded: Sendable, Equatable {
        /// No authorized connection of the client is left.
        case clientGone
        /// A connection that dies backed up never reports draining, so the pause it asked for is lifted for it.
        case lift
        /// Another connection of the client is backed up and will lift the pause itself, or the one that ended was never let in.
        case keep
    }

    static func hasBackedUpConnection(clientID: String, among connections: [ClientConnectionState]) -> Bool {
        connections.contains { $0.isAuthorized && $0.clientID == clientID && $0.isBackedUp }
    }

    /// - Parameter surviving: every connection still held, of any client, without the one that ended.
    public static func afterConnectionEnded(
        clientID: String,
        wasAuthorized: Bool,
        surviving: [ClientConnectionState]
    ) -> AfterConnectionEnded {
        guard surviving.contains(where: { $0.isAuthorized && $0.clientID == clientID }) else { return .clientGone }
        guard wasAuthorized, !hasBackedUpConnection(clientID: clientID, among: surviving) else { return .keep }
        return .lift
    }
}
