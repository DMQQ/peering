import Foundation

extension QuicFrameLink {
    /// What quiche measures about the path, and the datagrams it has not sent yet: what the picture's bitrate is set from.
    public var pathSample: QuicConnection.PathSample? { lock.withLock { session }?.connection.pathSample }
    public var datagramBacklogBytes: Int { lock.withLock { session }?.connection.datagramBacklogBytes ?? 0 }

    // MARK: - Paths

    /// What path work sees on the carrier's queue.
    public struct PathContext {
        public let connection: QuicConnection
        public let local: QuicAddress
        public let relay: QuicAddress?
        /// Since any packet last arrived.
        public let silence: Duration?
        /// Since a packet last arrived from the relay, and from anywhere else.
        public let relaySilence: Duration?
        public let elsewhereSilence: Duration?
        let sockets: PathSockets

        public func knock(_ address: QuicAddress) { sockets.knock(address) }
        public func echo(_ address: QuicAddress) { sockets.sendProbe(address) }
        public func takeProbeReplies() -> [QuicAddress] { sockets.takeProbeReplies() }
        public func refreshRelayBinding() { sockets.refreshRelayBinding() }
    }

    /// Runs `work` on the carrier's queue, then sends what it queued. `work` gets nil before the connection exists, or when the carrier cannot move paths.
    public func onPath(_ work: @escaping @Sendable (PathContext?) -> Void) {
        carrier.queue.async { [weak self] in
            guard let self, let connection = lock.withLock({ session })?.connection, let sockets = carrier.paths?() else { return work(nil) }
            work(PathContext(
                connection: connection, local: sockets.local, relay: sockets.relay, silence: sockets.silence,
                relaySilence: sockets.relaySilence, elsewhereSilence: sockets.elsewhereSilence, sockets: sockets
            ))
            carrier.flush()
        }
    }

    /// Sends this end's packets for `route`'s address through the relay from now on, the relay told where this end is by a bare-token bind. For a phone whose session started on the LAN and is about to move there.
    public func useRelay(_ route: QuicEndpoint.RelayRoute) {
        endpoint?.useRelay(route)
    }
}
