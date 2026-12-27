import Foundation

extension QuicFrameLink {
    /// What moves this link's packets: a socket of its own (``QuicEndpoint``) or a share of a listener's (``QuicListener``). Every closure runs on `queue`.
    struct Carrier: Sendable {
        let queue: DispatchQueue
        let flush: @Sendable () -> Void
        let cancel: @Sendable () -> Void
        /// The socket-side half of ``PathContext``. Nil when the carrier cannot move paths.
        var paths: (@Sendable () -> PathSockets?)?
        var hasPacedPackets: @Sendable () -> Bool = { false }
        var writePacedNow: @Sendable () -> Void = {}
    }

    /// What a path mover needs from the socket under a link, on the carrier's queue.
    struct PathSockets {
        let local: QuicAddress
        let relay: QuicAddress?
        let silence: Duration?
        /// Nil where the carrier does not track them.
        var relaySilence: Duration?
        var elsewhereSilence: Duration?
        let knock: (QuicAddress) -> Void
        let refreshRelayBinding: () -> Void
        var sendProbe: (QuicAddress) -> Void = { _ in }
        var takeProbeReplies: () -> [QuicAddress] = { [] }
        var probeRoundTrip: (QuicAddress) -> Duration? = { _ in nil }
    }
}

extension QuicFrameLink.Carrier {
    /// A link with a socket of its own.
    init(endpoint: QuicEndpoint) {
        self.init(
            queue: endpoint.queue,
            flush: { [weak endpoint] in endpoint?.flush() },
            cancel: { [weak endpoint] in endpoint?.cancel() },
            paths: { [weak endpoint] in
                guard let endpoint else { return nil }
                return QuicFrameLink.PathSockets(
                    local: endpoint.localAddress,
                    relay: endpoint.relayAddress,
                    silence: endpoint.silence,
                    relaySilence: endpoint.relaySilence,
                    elsewhereSilence: endpoint.elsewhereSilence,
                    knock: { endpoint.knock($0) },
                    refreshRelayBinding: { endpoint.refreshRelayBinding() },
                    sendProbe: { endpoint.sendProbe(to: $0) },
                    takeProbeReplies: { endpoint.takeProbeReplies() },
                    probeRoundTrip: { endpoint.probeRoundTrip(of: $0) }
                )
            },
            hasPacedPackets: { [weak endpoint] in endpoint?.hasPacedPackets ?? false },
            writePacedNow: { [weak endpoint] in endpoint?.writePacedNow() }
        )
    }
}
