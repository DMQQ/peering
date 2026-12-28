/// Where what a client's shells and chats say is sent, by the connection that asked for it.
///
/// A phone can have two connections for a moment: it dials again before the Mac knows the old one is dead. The one that asked last is the one it is using, and when that one ends output goes back to the newest of the rest that asked. Kept as one slot a client, the slot stayed aimed at the connection that had gone and the one left heard nothing until it asked again.
///
/// Pure. The caller holds its own lock around each call and sends outside it.
public struct ClientSinks<Connection: Hashable & Sendable, Sink: Sendable>: Sendable {
    private struct Asker: Sendable {
        let connection: Connection
        let sink: Sink
    }

    /// Each client's connections that asked, the one that asked last at the end.
    private var askers: [String: [Asker]] = [:]

    public init() {}

    public mutating func asked(_ connection: Connection, of clientID: String, sink: Sink) {
        var mine = askers[clientID, default: []]
        mine.removeAll { $0.connection == connection }
        mine.append(Asker(connection: connection, sink: sink))
        askers[clientID] = mine
    }

    public func sink(for clientID: String) -> Sink? {
        askers[clientID]?.last?.sink
    }

    /// One connection has gone. Its client may have another.
    public mutating func connectionEnded(_ connection: Connection, of clientID: String) {
        guard var mine = askers[clientID] else { return }
        mine.removeAll { $0.connection == connection }
        askers[clientID] = mine.isEmpty ? nil : mine
    }

    /// No connection of the client is left.
    public mutating func clientGone(_ clientID: String) {
        askers[clientID] = nil
    }
}
