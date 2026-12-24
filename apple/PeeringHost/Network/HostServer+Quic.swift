import Foundation
import RemoteCore
import os

private let quicLog = Logger(subsystem: "pl.dmq.peering.host", category: "quic")

extension HostServer {
    /// Waits for the phone behind the relay as well as on the LAN: the allocation becomes one more socket of the QUIC listener. A phone connecting through it opens a new session; one whose session began on the LAN arrives on the connection it already has.
    func listenOverQuic(_ relaySession: RelaySession) {
        queue.async { [weak self] in
            guard let self, isListening, let listener = quicListener else { return }
            guard let relayAddress = QuicAddress.resolve(host: relaySession.videoHost, port: relaySession.videoPort) else {
                emit(.failed("The relay's address could not be resolved"))
                return
            }
            do {
                let tcp = QuicEndpoint.StreamRoute(host: relaySession.controlHost, port: relaySession.controlPort)
                try listener.attachRelay(QuicEndpoint.RelayRoute(address: relayAddress, token: relaySession.videoToken, stream: tcp))
            } catch {
                Analytics.failed(error, in: .network)
                emit(.failed("Could not wait for the phone over QUIC: \(error.localizedDescription)"))
            }
        }
    }

    /// Held by its own callback until the handshake finishes or the link closes; nothing else owns a link that has no session yet. `relay` is nil for a phone on the LAN.
    func awaitHandshake(of link: QuicFrameLink, relay: QuicEndpoint.RelayRoute?) {
        link.onEstablished = { [weak self, link] in
            link.onEstablished = nil
            self?.queue.async { self?.acceptQuic(link, relay: relay) }
        }
    }

    /// A session that began on the LAN came through a relay port: from now on the Mac knocks and keeps the route, as for one that began there.
    func adoptRelay(_ route: QuicEndpoint.RelayRoute, for link: QuicFrameLink) {
        queue.async { [weak self] in
            guard let self, let peer = quicPeers[ObjectIdentifier(link)]?.peer else { return }
            peer.run(directPath(for: link, route: route))
        }
    }

    private func acceptQuic(_ link: QuicFrameLink, relay: QuicEndpoint.RelayRoute?) {
        let relayed = relay != nil
        let address = relayed ? "relay-quic-\(UUID().uuidString.prefix(8))" : (link.peerAddress?.hostText ?? "lan-quic")
        let pinned = link.peerPublicKey.map { pins.contains(publicKey: $0) } ?? false
        guard admitBeforeAuthentication(address: address, presentsPinnedKey: pinned) else {
            link.close(reason: "refused")
            return
        }
        quicLog.notice("a phone arrived over QUIC \(relayed ? "through the relay" : "on the LAN", privacy: .public)")
        let peer = PeerConnection(quic: link, queue: queue)
        quicPeers = quicPeers.filter { $0.value.peer != nil }
        quicPeers[ObjectIdentifier(link)] = WeakPeer(peer: peer)
        if let relay { peer.directPath = directPath(for: link, route: relay) }
        start(peer, address: address, tunnel: nil, relayed: relayed)
    }

    /// This Mac's own addresses (private, global IPv6, Tailscale) on the listener's port, then the router's forward if there is one, at most eight in all.
    func currentCandidates() -> [String]? {
        guard let port = quicListener?.localPort else { return nil }
        return HostCandidates.current(port: port, includeLocal: true, forward: quicPortMapping.mapped)
    }

    func announceCandidates(on link: QuicFrameLink) {
        guard let addresses = currentCandidates(),
              let payload = try? MessageCodec.encode(DirectCandidates(addresses: addresses))
        else { return }
        link.send(Frame(kind: .directCandidates, payload: payload))
    }

    /// From a session's periodic recheck: only a changed list is worth sending, and every session hears it.
    func announceCandidatesIfChanged() {
        guard let current = currentCandidates(), current != lastAnnouncedCandidates else { return }
        lastAnnouncedCandidates = current
        announceCandidatesAgain()
    }

    /// This Mac's network changed: every authorized session hears its new addresses, which replace the old ones. A stranger through the relay has no business knowing this network's layout.
    func announceCandidatesAgain() {
        for peer in quicPeers.values.compactMap(\.peer) where connections.isAuthorized(key: peer.peerPublicKey) {
            if let link = peer.quic { announceCandidates(on: link) }
        }
    }

    /// The Mac knocks so its NAT lets the phone's probes in, and follows the phone onto whichever path validates.
    private func directPath(for link: QuicFrameLink, route: QuicEndpoint.RelayRoute) -> QuicDirectPath {
        QuicDirectPath(link: link, relay: route.address, role: .listener, videoToken: route.token) { [weak self] change in
            switch change {
            case .onPath(let path):
                quicLog.notice("the session moved to the \(path.rawValue, privacy: .public) path")
                self?.callbacks.onDirectPathChanged?()
            case .report(let outcome):
                quicLog.notice("direct path: \(outcome.summary, privacy: .public)")
            case .verdictDue:
                quicLog.notice("direct path: no answer within \(Int(ClientSession.DirectPath.verdictAfter), privacy: .public) seconds")
            case .recheckCandidates:
                self?.queue.async { self?.announceCandidatesIfChanged() }
            case .renewRelay, .probeRefused:
                break
            }
        }
    }
}

/// A QUIC session's connection, held weakly so the table of them never keeps a finished one alive.
struct WeakPeer {
    weak var peer: PeerConnection?
}

extension HostServer {
    /// Quit only. No goodbye frame, on purpose: after "host stopped" a phone stops retrying, and an update or relaunch is back in seconds.
    func closeConnectionsForQuit() {
        queue.sync { quicListener }?.cancelAndWait()
    }
}
