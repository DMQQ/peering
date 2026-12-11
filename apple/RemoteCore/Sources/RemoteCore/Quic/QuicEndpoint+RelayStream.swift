import Foundation
import os

private let relayStreamLog = Logger(subsystem: "pl.dmq.peering", category: "quic")

extension QuicEndpoint {
    /// The relay's TCP port, where this end's packets go when UDP to the relay is blocked.
    public struct StreamRoute: Sendable, Equatable {
        public let host: String
        public let port: UInt16

        public init(host: String, port: UInt16) {
            self.host = host
            self.port = port
        }
    }

    /// Asks the relay over UDP whether it is reachable. With no answer, and nothing else heard from it,
    /// UDP to the relay is blocked rather than the Mac slow to arrive, so packets move to TCP. Call on `queue`.
    func probeRelayReachability() {
        guard relay?.stream != nil else { return }
        for delay in [0.0, 0.4, 0.8] {
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.sendRelayPing() }
        }
        queue.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.carryOverStreamIfUnanswered() }
    }

    private func sendRelayPing() {
        guard !closed, !relayAnswered, let relay else { return }
        write(relay.token + RelayStreamFrames.ping, to: relay.address)
    }

    private func carryOverStreamIfUnanswered() {
        guard !closed, !relayAnswered, relaySilence == nil, relayStream == nil,
              let relay, let route = relay.stream,
              let carrier = RelayStreamCarrier(route: route, token: relay.token, queue: queue) else { return }
        relayStreamLog.notice("the relay did not answer over UDP; carrying this session over TCP")
        carrier.onPacket = { [weak self] packet in
            guard let self, let address = self.relay?.address else { return }
            if receivePacket(packet, from: address) { afterReceiving() }
        }
        // An older relay closes a video token on its TCP port; UDP stays the route then.
        carrier.onFailed = { [weak self, weak carrier] in
            guard let self, relayStream === carrier else { return }
            relayStream = nil
            relayStreamLog.notice("the relay's TCP carrier closed; back to UDP")
        }
        relayStream = carrier
        bindRelay()
        flush()
    }
}
