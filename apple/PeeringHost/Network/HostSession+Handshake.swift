import CryptoKit
import Foundation
import PeeringKit
import Network
import RemoteCore
import Security
import os

extension HostSession.SessionError {
    var isDeviceRefusal: Bool {
        if case .anotherDeviceConnected = self { return true }
        return false
    }
}

extension HostSession {
    func handle(_ frame: Frame) {
        // Stamped for every frame: liveness is "anything at all arrived".
        lastHeard = DispatchTime.now()
        do {
            try route(frame)
        } catch {
            // A second phone turned away is the one-device policy working. The phone's own `connect_failed` already counts it, and tracking it here made a defect of a refusal.
            if (error as? SessionError)?.isDeviceRefusal != true {
                Analytics.failed(error, in: .network, context: ["operation": "route client frame"])
            }
            fail(error)
        }
    }

    func route(_ frame: Frame) throws {
        switch state {
        case .awaitingRole:
            try handleRole(frame)
        case .awaitingHello:
            try handleClientHello(frame)
        case .awaitingClientCommit:
            try handleClientCommit(frame)
        case .awaitingClientReveal:
            try handleClientReveal(frame)
        case .awaitingConfirmation:
            try handlePairConfirm(frame)
        case .awaitingApproval:
            break
        case .ready:
            try handleCommand(frame)
        case .failed:
            break
        }
    }

    func handleRole(_ frame: Frame) throws {
        guard frame.kind == .connectionRole else {
            throw SessionError.unexpectedFirstFrame(frame.kind)
        }
        guard let role = frame.payload.first.flatMap(ConnectionRole.init(rawValue:)) else {
            throw SessionError.unexpectedFirstFrame(frame.kind)
        }

        switch role {
        case .control:
            state = .awaitingHello
        case .video:
            // No handshake of its own: the video pipeline checks for an authenticated control session with
            // the same key. Parked at `.failed` so the next frame is not read as a hello.
            state = .failed
            isVideoConnection = true
            onVideoConnection?(connection)
        }
    }

    func handleClientHello(_ frame: Frame) throws {
        guard frame.kind == .clientHello else { throw SessionError.unexpectedMessage(frame.kind) }
        let hello = try decodeControl(ClientHello.self, from: frame, as: .clientHello)

        try checkAcceptable(hello)

        // The key comes from the TLS certificate, never the message, or pinning would be pointless.
        guard let presentedKey = connection.peerPublicKey else { throw SessionError.noPeerCertificate }

        clientID = hello.clientID
        clientName = hello.clientName
        peerPublicKey = presentedKey
        adoptCapabilities(of: hello)

        let existingPin = pins.pin(for: clientID)
        if let existingPin, !SPKI.matches(existingPin, presentedKey) {
            throw SessionError.clientKeyMismatch(clientID: clientID)
        }

        // The pin was matched above, so a device holding one has proved who it is; only such a device may displace a present phone.
        let takesOver = hello.takesOver == true && existingPin != nil
        if let admitsClient, !admitsClient(hello.clientID, takesOver) { throw SessionError.anotherDeviceConnected }

        let alreadyPaired = ClientHello.hostTreatsAsPaired(clientKeyIsPinned: existingPin != nil, lostPairing: hello.lostPairing)
        // Only a device that has proved a pinned key; one still pairing waits for ``finishPairing``. Announced at its hello, any device on the network stood in the session list, woke the display and held this Mac awake without pairing.
        if alreadyPaired { announce(hello, presentedKey: presentedKey) } else { helloAwaitingPairing = hello }
        // Before the hello goes out: the phone's first frame after it may already be on a stream.
        startStreamsIfAsked()
        send(.serverHello, serverHello(alreadyPaired: alreadyPaired))
        if alreadyPaired, let source = hello.resumeSource {
            onCommand?(.setCaptureSource(source))
        }

        if alreadyPaired {
            becomeReady()
            return
        }
        try beginPairing()
    }

    private func checkAcceptable(_ hello: ClientHello) throws {
        guard hello.protocolVersion == ProtocolInfo.version else {
            throw SessionError.protocolMismatch(client: hello.protocolVersion, host: ProtocolInfo.version)
        }
        guard ControlPayloadSize.fitsIdentifier(hello.clientID), ControlPayloadSize.fitsIdentifier(hello.clientName) else {
            throw SessionError.oversizedIdentifier
        }
    }

    func announce(_ hello: ClientHello, presentedKey: Data) {
        announced = true
        HostTelemetry.sessionOpened(clientID: clientID, sessionRef: hello.sessionRef, clientPlatform: hello.clientPlatform, viaRelay: arrivedThroughRelay)
        emit(.clientConnected(
            clientID: clientID,
            clientName: clientName,
            viaRelay: arrivedThroughRelay,
            acceptsFileOffers: hello.acceptsFileOffers == true,
            detail: "\(connection.negotiatedTLSVersion) · \(presentedKey.count)-byte key"
        ))
    }

    private func adoptCapabilities(of hello: ClientHello) {
        declaredVideoCodecs = hello.videoCodecs
        clientSupportsDirectCandidates = hello.supportsDirectCandidates == true
        clientSupportsStreams = hello.supportsStreams == true
        clientSupportsFrontmostApp = hello.supportsFrontmostApp == true
        clientReadsAgentThinking = hello.readsAgentThinking == true
        clientReadsWallpaper = hello.readsWallpaper == true
        clientReadsHostSettings = hello.readsHostSettings == true
        clientAcceptsFileOffers = hello.acceptsFileOffers == true
        peerSkipsUnknownMessages = hello.skipsUnknownMessages == true
    }

    /// What this Mac says about itself, and which optional features it will answer.
    private func serverHello(alreadyPaired: Bool) -> ServerHello {
        let build = HostBuild.ofThisApp()
        return ServerHello(
            serverID: device.id,
            hostName: device.name,
            protocolVersion: ProtocolInfo.version,
            alreadyPaired: alreadyPaired,
            // No hardware addresses: this hello precedes pairing, so any LAN device could collect them.
            macAddresses: alreadyPaired ? NetworkInterfaceInfo.hardwareMACAddresses() : nil,
            supportsVirtualDisplayManagement: VirtualDisplay.isAvailable,
            pushesTerminalAlertsWhileConnected: true,
            // Which agents, since the set grows and a phone cannot guess it from the version.
            agentChatAgents: AgentSessionManager.chatAgents.keys.sorted(),
            hostPlatform: "macos",
            supportsDirectInput: true,
            supportsStreams: streams != nil ? true : nil,
            answersPathPings: true,
            acceptsClientCandidates: true,
            quitsApplications: true,
            raisesApplications: true,
            searchesFiles: true,
            acceptsHostSettings: true,
            hostAppVersion: build.appVersion,
            hostAppBuild: build.appBuild,
            hostSystemVersion: build.systemVersion,
            skipsUnknownMessages: true
        )
    }
}
