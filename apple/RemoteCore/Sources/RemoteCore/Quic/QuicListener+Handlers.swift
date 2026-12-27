import Foundation

extension QuicListener {
    /// What the listener tells its owner, each on `queue`. Given to the initialiser they are in place before the first packet is read; set as properties afterwards, anything that happened first is held and handed over.
    public struct Handlers: Sendable {
        public var onLink: (@Sendable (QuicFrameLink, QuicEndpoint.RelayRoute?) -> Void)?
        public var onRelayAdopted: (@Sendable (QuicFrameLink, QuicEndpoint.RelayRoute) -> Void)?
        public var onRelayCarriedOverTCP: (@Sendable () -> Void)?
        public var onRelayUnused: (@Sendable () -> Void)?

        public init(
            onLink: (@Sendable (QuicFrameLink, QuicEndpoint.RelayRoute?) -> Void)? = nil,
            onRelayAdopted: (@Sendable (QuicFrameLink, QuicEndpoint.RelayRoute) -> Void)? = nil,
            onRelayCarriedOverTCP: (@Sendable () -> Void)? = nil,
            onRelayUnused: (@Sendable () -> Void)? = nil
        ) {
            self.onLink = onLink
            self.onRelayAdopted = onRelayAdopted
            self.onRelayCarriedOverTCP = onRelayCarriedOverTCP
            self.onRelayUnused = onRelayUnused
        }
    }

    /// A new connection's link, before its handshake finishes, with the relay route it came through (nil on the LAN); called on `queue`.
    public var onLink: (@Sendable (QuicFrameLink, QuicEndpoint.RelayRoute?) -> Void)? {
        get { linkHandler.current }
        set { linkHandler.set(newValue) }
    }

    /// A connection that already existed arrived through a newly attached relay port: a session carried from the LAN onto the relay. Called on `queue`.
    public var onRelayAdopted: (@Sendable (QuicFrameLink, QuicEndpoint.RelayRoute) -> Void)? {
        get { relayAdoptedHandler.current }
        set { relayAdoptedHandler.set(newValue) }
    }

    /// The relay did not answer over UDP and a port moved to its TCP one. Called on `queue`.
    public var onRelayCarriedOverTCP: (@Sendable () -> Void)? {
        get { relayCarriedOverTCPHandler.current }
        set { relayCarriedOverTCPHandler.set(newValue) }
    }

    /// A relay port's arrival window passed with no phone, through it or on the LAN. Called on `queue`.
    public var onRelayUnused: (@Sendable () -> Void)? {
        get { relayUnusedHandler.current }
        set { relayUnusedHandler.set(newValue) }
    }

    /// quiche answers a hello it refuses, most often one for another protocol version, with a close that says why. Sent before the connection is dropped: unsent, the phone waited out its timeout and learned nothing.
    func sendRefusal(of entry: Entry, to peer: QuicAddress, from source: in6_addr?, port: RelayPort?) {
        entry.replyVia[peer] = port?.fd
        entry.replyFrom[peer] = port == nil ? source : nil
        for packet in entry.connection.outgoing() { send(packet, for: entry) }
    }
}
