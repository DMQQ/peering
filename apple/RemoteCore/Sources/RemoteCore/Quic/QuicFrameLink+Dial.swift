import Foundation

extension QuicFrameLink {
    /// What a link with its own socket tells its owner, given when it is made so each is in place before the first packet moves. Set as properties after the dial, they were assigned from the owner's thread while the queue was already running, and a handshake that finished first went unannounced until the next packet.
    public struct Handlers: Sendable {
        /// As ``QuicFrameLink/onFrame``.
        public var onFrame: (@Sendable (Frame) -> Void)?
        /// Once the handshake is done and the peer's certificate is known, with the link, which the owner may not hold yet.
        public var onEstablished: (@Sendable (QuicFrameLink) -> Void)?
        /// Once, with why the connection ended.
        public var onEnded: (@Sendable (QuicConnection.Ending) -> Void)?

        public init(
            onFrame: (@Sendable (Frame) -> Void)? = nil,
            onEstablished: (@Sendable (QuicFrameLink) -> Void)? = nil,
            onEnded: (@Sendable (QuicConnection.Ending) -> Void)? = nil
        ) {
            self.onFrame = onFrame
            self.onEstablished = onEstablished
            self.onEnded = onEnded
        }
    }

    /// What this end closes a connection with when the peer's bytes are not frames, or are too many for a peer not yet proven, so the owner can tell either from a close it asked for.
    static let unreadableStream = "unreadable stream"
    static let tooMuchBeforeHello = "too much before the hello"

    /// The phone's end: dials `peer`, which is the relay when `relay` is given. `frameLimit` is in place for the first packet, as ``limitFrames(to:)`` after the dial cannot promise.
    public static func dial(
        _ peer: QuicAddress, relay: QuicEndpoint.RelayRoute?, configuration: QuicConfiguration, label: String, handlers: Handlers = Handlers(),
        frameLimit: UInt32 = FrameDecoder.maxFrameLength
    ) throws -> QuicFrameLink {
        let endpoint = try QuicEndpoint.connect(to: peer, configuration: configuration, queue: DispatchQueue(label: label), relay: relay)
        return QuicFrameLink(endpoint: endpoint, handlers: handlers, frameLimit: frameLimit)
    }

    /// The Mac's end: waits for the phone behind the relay, or on `port` when `relay` is nil.
    public static func listen(
        port: UInt16, relay: QuicEndpoint.RelayRoute?, configuration: QuicConfiguration, label: String, handlers: Handlers = Handlers()
    ) throws -> QuicFrameLink {
        let endpoint = try QuicEndpoint.listen(port: port, configuration: configuration, queue: DispatchQueue(label: label), relay: relay)
        return QuicFrameLink(endpoint: endpoint, handlers: handlers)
    }
}
