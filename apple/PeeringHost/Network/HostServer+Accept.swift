import Foundation
import PeeringKit
import Network
import RemoteCore
import os

private let videoLog = Logger(subsystem: "pl.dmq.peering.host", category: "video")

extension HostServer {
    /// A callback for `session` that does nothing once the server or the session is gone, so neither is kept alive by the other's closure.
    func bind<each Input>(
        to session: HostSession,
        _ body: @escaping @Sendable (HostServer, HostSession, repeat each Input) -> Void
    ) -> @Sendable (repeat each Input) -> Void {
        { [weak self, weak session] (input: repeat each Input) in
            guard let self, let session else { return }
            body(self, session, repeat each input)
        }
    }

    func accept(_ connection: NWConnection) {
        let origin = ConnectionOrigin(connection)
        let tunnel = connections.claimTunnel(loopbackPort: origin.loopbackPort, now: .now)
        let address = tunnel.map { "relay-\($0.id)" } ?? origin.address
        guard admitBeforeAuthentication(address: address) else {
            connection.cancel()
            tunnel?.bridge.cancel()
            return
        }
        let peer = PeerConnection(connection: connection, queue: queue)
        start(peer, address: address, tunnel: tunnel, relayed: tunnel != nil)
    }

    /// Everything after admission, shared by a TCP connection and a QUIC one.
    func start(_ peer: PeerConnection, address: String, tunnel: HostConnections.RelayTunnel?, relayed: Bool) {
        let session = HostSession(
            connection: peer,
            identity: identity,
            device: device,
            pins: pins,
            // A relayed connection arrives through the loopback bridge; only the pending allocation knows its origin.
            arrivedThroughRelay: relayed,
            address: address,
            emit: { [weak self] event in self?.emit(event) }
        )
        installRequestHandlers(on: session)
        installPairingPrompt(on: session, address: address)
        session.admitsClient = { [weak self, weak session] clientID, takesOver in
            guard let self, let session else { return false }
            return admitDevice(clientID: clientID, takesOver: takesOver, joining: session)
        }
        session.streamLink = tunnel?.bridge.streamLink
        installVideoHandlers(on: session, peer: peer, tunnel: tunnel)
        installLifecycleHandlers(on: session, relayed: relayed, picturesOnSessionConnection: relayed || peer.quic != nil, relayBridge: tunnel?.bridge)
        connections.add(session)
        session.start()
    }

    /// Routes what a phone asks for to the part of the host that answers it.
    private func installRequestHandlers(on session: HostSession) {
        session.onCommand = { [weak self, weak session] command in
            switch HostCommandRoute(command) {
            case .hostSettings(let patch):
                self?.answerHostSettings(of: session, patch: patch)
            case .session, .capture, .model, .input:
                self?.callbacks.onCommand?(command)
            }
        }
        session.onRequestClipboard = { [weak self] reply in
            guard let handler = self?.callbacks.onRequestClipboard else { return reply(nil) }
            handler(reply)
        }
        session.onReceiveClipboard = { [weak self] payload, done in
            guard let handler = self?.callbacks.onReceiveClipboard else { return done() }
            handler(payload, done)
        }
        session.onTerminalRequest = bind(to: session) { server, session, request, sink in
            if case .registerPushToken(let token) = request, token.isEmpty { server.activityPublisher.forget(clientID: session.clientID) }
            server.terminalManager.handle(clientID: session.clientID, connection: session.id, request: request, sink: sink)
        }
        session.onBackPressure = bind(to: session) { server, session, backedUp in
            server.terminalManager.setOutputPaused(backedUp, clientID: session.clientID)
            server.agentManager.setOutputPaused(backedUp, clientID: session.clientID)
        }
        session.onAgentRequest = bind(to: session) { server, session, request, sink in
            server.agentManager.handle(clientID: session.clientID, connection: session.id, request: request, sink: sink)
        }
        session.onPreviewRequest = bind(to: session) { server, session, command, sink in
            server.previewProxy.handle(clientID: session.clientID, command: command, sink: sink)
        }
        session.onClientBackground = bind(to: session) { server, session, background in
            server.presence.backgroundChanged(clientID: session.clientID, session: session.sessionID, background: background)
            server.activityPublisher.changed(clientID: session.clientID)
        }
        session.onActivityToken = bind(to: session) { server, session, tokens in
            server.activityPublisher.tokens(clientID: session.clientID, tokens)
        }
    }

    private func installVideoHandlers(on session: HostSession, peer: PeerConnection, tunnel: HostConnections.RelayTunnel?) {
        session.onVideoTransportRequest = bind(to: session) { server, session, request in
            server.callbacks.onVideoTransport?(session.peerPublicKey, request, peer)
        }
        session.onVideoEnabled = bind(to: session) { server, session, enabled in
            server.callbacks.onVideoEnabled?(session.peerPublicKey, enabled)
        }
        session.onVideoCodecsDeclared = bind(to: session) { server, session, codecs in
            server.callbacks.onClientVideoCodecs?(session.peerPublicKey, codecs)
        }
        // Only relayed sessions have a datagram lane; a direct one has its own video connection.
        if let relaySession = tunnel?.session {
            session.onVideoKeyRequest = { [weak self, weak session] in
                guard let self, let session else { return nil }
                return callbacks.onVideoKeyRequest?(session.peerPublicKey, relaySession, session.capabilities.supportsDirectCandidates, tunnel?.bridge)
            }
        }
        session.onVideoConnection = { [weak self] videoPeer in
            self?.videoConnectionArrived(videoPeer)
        }
    }

    private func installLifecycleHandlers(on session: HostSession, relayed: Bool, picturesOnSessionConnection: Bool, relayBridge: RelayControlBridge?) {
        // Every session: it hands over a relayed video connection.
        session.onAuthorized = bind(to: session) { server, session, controlPeer in
            server.evictRivals(of: session)
            server.presence.connected(clientID: session.clientID, session: session.sessionID)
            server.terminalManager.connected(clientID: session.clientID)
            server.activityPublisher.sessionBegan(clientID: session.clientID, viaRelay: relayed)
            if let link = controlPeer.quic { server.announceCandidates(on: link) }
            if picturesOnSessionConnection { server.callbacks.onVideoConnection?(controlPeer) }
            if session.capabilities.readsHostSettings { server.answerHostSettings(of: session, patch: nil) }
            if session.capabilities.readsWallpaper {
                Task { @MainActor in WallpaperSnapshot.make { [weak session] jpeg in session?.sendWallpaper(jpeg) } }
            }
        }
        // Strong in `session`: a session removed from the table while it closes must still be around to report its end.
        session.onEnded = OneShotCallback { [weak self] in
            self?.sessionEnded(session, relayBridge: relayBridge)
        }
    }

    /// A video connection carries no handshake of its own, so it is accepted only when an authorized control session holds the same key.
    private func videoConnectionArrived(_ videoPeer: PeerConnection) {
        guard let key = videoPeer.peerPublicKey, connections.isAuthorized(key: key) else {
            // The only authorization a video connection gets: TLS accepts any self-signed chain, so the handshake proves nothing.
            videoLog.notice("refused a video connection with no authorized control session")
            emit(.failed("Refused a video connection from an unauthorized client"))
            videoPeer.cancel()
            return
        }
        videoPeer.limitFrames(to: nil)
        connections.add(video: videoPeer, clientKey: key)
        let previousClose = videoPeer.onClose
        videoPeer.onClose = { [weak self, weak videoPeer] error in
            previousClose?(error)
            guard let self, let videoPeer else { return }
            connections.remove(video: videoPeer)
        }
        callbacks.onVideoConnection?(videoPeer)
        if let control = connections.controlConnection(key: key) {
            callbacks.onAudioRoute?(videoPeer, control)
        }
    }

    private func sessionEnded(_ session: HostSession, relayBridge: RelayControlBridge?) {
        connections.remove(session)
        presence.disconnected(clientID: session.clientID, session: session.sessionID)
        releaseHeldInput(of: session)
        // Before anything is resumed for a connection the phone still has: what its shells and chats say next must not go to the one that ended.
        terminalManager.connectionEnded(session.id, clientID: session.clientID)
        agentManager.connectionEnded(session.id, clientID: session.clientID)
        switch connections.outputPause(afterEnding: session) {
        case .clientGone:
            if session.wasAuthorized {
                activityPublisher.sessionEnded(clientID: session.clientID, byHost: session.closedByHost && !session.endedForSilence)
            }
            terminalManager.disconnect(clientID: session.clientID)
            agentManager.disconnect(clientID: session.clientID)
            previewProxy.disconnect(clientID: session.clientID)
        case .lift:
            // The pause is kept per client, and a connection that dies backed up never reports draining: its shells and chats would stay held while the phone's other connection is fine.
            terminalManager.setOutputPaused(false, clientID: session.clientID)
            agentManager.setOutputPaused(false, clientID: session.clientID)
        case .keep:
            break
        }
        // Its video streams end with it, or the screen keeps flowing to a client believed gone.
        if !session.isVideoConnection, !connections.isAuthorized(key: session.peerPublicKey) {
            closeVideoConnections(for: session.peerPublicKey)
            callbacks.onClientVideoCodecs?(session.peerPublicKey, nil)
            callbacks.onHostSettingsClientLeft?(session.peerPublicKey)
        }
        if let relayBridge {
            relayBridge.cancel()
            connections.releaseActiveTunnel(bridge: relayBridge)
        }
    }

    /// Applies what a phone asked to change, if anything, and tells that phone how the settings stand.
    private func answerHostSettings(of session: HostSession?, patch: HostSettings?) {
        guard let session, session.isAuthorized, let handler = callbacks.onHostSettings else { return }
        handler(session.peerPublicKey, patch) { [weak session] settings in session?.sendHostSettings(settings) }
    }

    private func closeVideoConnections(for clientKey: Data?) {
        guard let clientKey else { return }
        for peer in connections.takeVideo(clientKey: clientKey) { peer.cancel() }
    }
}
