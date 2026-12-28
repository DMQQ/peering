import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    /// What the one dial was told and when it began. Written once, as the dial starts.
    struct DialFacts {
        /// The path the session is on before anything moves it, which ``PathState/reported`` stands for until a mover reports one. Only a relay dial starts on the relay.
        private(set) var path: PathKind = .relay
        /// The device ID a first pairing was dialled by, checked against the Mac's answer.
        private(set) var pairingHostID: String?
        private var startedAt: TimeInterval?
        private(set) var millisecondsToReady: Int?

        init() {}

        init(to target: Target, at now: TimeInterval) {
            path = target.pathKind
            pairingHostID = target.isFirstPairing ? target.hostID : nil
            startedAt = now
        }

        mutating func reachedReady(at now: TimeInterval) {
            millisecondsToReady = startedAt.map { Int(((now - $0) * 1000).rounded()) }
        }
    }

    /// Asks the relay for a session with a Mac and connects through it over QUIC. Both relay targets share this; only the pin differs.
    func openRelayTunnel(
        to connection: ClientConnection,
        hostID: String,
        entitlement: RelayEntitlement,
        pinnedServerKey: Data?,
        timeout: TimeInterval
    ) async throws {
        // Signed here, because this is where the key and the ID are both in hand. A failure to
        // sign is not a failure to connect: the relay falls back to metering the announced ID.
        let clientProof = try? RelayDeviceProof.makeClientProof(clientID: clientID, identity: identity)
        let allocation = try await relayRoutes.requestSession(hostID, clientID, entitlement, clientProof)
        let answered = take(.relayAnswered)
        guard answered.wasTaken else { throw ConnectAttemptEnded() }
        announce(answered)

        if let remaining = allocation.remainingSeconds {
            emit(.relayRemaining(seconds: remaining))
        }
        // One QUIC connection through the relay's UDP port carries the whole session: streams for control, datagrams for the picture and sound.
        try await connection.connectQuic(
            relay: allocation,
            identity: identity,
            pinnedServerKey: pinnedServerKey,
            timeout: timeout
        )
        try requireLive(connection)
        startQuicDirectPath(on: connection, relay: allocation)
    }

    struct ConnectAttemptEnded: Error {}

    /// Whether `connection` is still the session's: it is installed once and taken away when the session ends.
    func isLive(_ connection: ClientConnection) -> Bool {
        lock.withLock { control === connection }
    }

    func requireLive(_ connection: ClientConnection) throws {
        guard isLive(connection) else { throw ConnectAttemptEnded() }
    }
}

extension ClientSession {
    // MARK: - Connect

    /// Runs the client side of the handshake and returns once the outcome is known. Returns rather than throws: every failure already reaches the UI as a ``Phase/failed(_:)`` event.
    /// A session dials once. A second call, whatever has happened since the first, dials nothing and is told ``Failure/busy``, so a double tap on "Connect" cannot leave two handshakes racing on one object.
    public func connect(to target: Target, timeout: TimeInterval = 10) async {
        let began = take(.dial(target.firstDialStep)) { dial = DialFacts(to: target, at: Self.monotonicNow()) }
        announce(began)
        guard began.wasTaken else { return }

        let connection = ClientConnection(label: "pl.dmq.peering.client.quic")
        // Until the Mac is proven it sends hellos and pairing steps, a few hundred bytes each: uncapped, whatever answered the dial could have this phone buffer 16 MiB a stream.
        connection.limitFrames(to: FrameDecoder.unprovenPeerFrameLimit)
        connection.onFrame = { [weak self] frame in self?.handle(frame) }
        connection.onClose = { [weak self] failure in self?.controlClosed(failure) }
        let installed = lock.withLock { () -> Bool in
            // A disconnect can land before the connection exists: installed then, it would dial for a session already ended.
            guard lifecycle.isLive else { return false }
            control = connection
            return true
        }
        guard installed else { return connection.cancel() }

        do {
            try await open(connection, to: target, timeout: timeout)
        } catch {
            return dialFailed(error, on: connection)
        }
        sayHello(on: connection, to: target)
    }

    private func open(_ connection: ClientConnection, to target: Target, timeout: TimeInterval) async throws {
        // Looked up and not insisted on: a first pairing has no pin; the handshake still checks a stored one.
        let pinned = target.hostID.flatMap { pins.pin(for: $0) }
        // Before anything is dialled: read as "no pin", an unreadable store dials unpinned and tells the Mac this phone lost its pairing.
        if pinned == nil, let hostID = target.hostID, pins.lookup(hostID) == .unreadable { throw Failure.pinsUnreadable }
        switch target {
        case .discovered(let host):
            // The Mac listens for QUIC on its TCP port number, on UDP.
            guard let address = await QuicLANAddress.resolve(host.endpoint) else {
                throw ClientConnection.Failure.lanAddressNotFound
            }
            try await connection.connectQuic(to: address, relay: nil, identity: identity, pinnedServerKey: pinned, timeout: timeout)
        case .address(let host, let port):
            try await connection.connectQuic(to: try Self.address(host, port), relay: nil, identity: identity, pinnedServerKey: nil, timeout: timeout)
        case .tailnet(let hostID, _, let host, let port):
            // Never without the pin: this route skips the relay, so the key is the only proof it reached this Mac.
            guard let pinned else { throw missingPin(for: hostID) }
            try await connection.connectQuic(to: try Self.address(host, port), relay: nil, identity: identity, pinnedServerKey: pinned, timeout: timeout)
        case .relay(let hostID, _, let entitlement):
            guard let pin = pins.pin(for: hostID) else { throw missingPin(for: hostID) }
            try await openRelayTunnel(to: connection, hostID: hostID, entitlement: entitlement, pinnedServerKey: pin, timeout: timeout)
        case .relayPairing(let hostID, _, let entitlement):
            try await openRelayTunnel(to: connection, hostID: hostID, entitlement: entitlement, pinnedServerKey: pinned, timeout: timeout)
        }
    }

    private static func address(_ host: String, _ port: UInt16) throws -> QuicAddress {
        guard let address = QuicAddress.resolve(host: host, port: port) else {
            throw ClientConnection.Failure.transport("\(host) is not an address this phone can reach.")
        }
        return address
    }

    private func missingPin(for hostID: String) -> Failure {
        pins.isUnreadable ? .pinsUnreadable : .noPinOnFile(hostID: hostID)
    }

    private func dialFailed(_ error: any Error, on connection: ClientConnection) {
        // `disconnect()` takes the connection away before cancelling it, so a dial that returns afterwards is finished, not a new failure.
        if error is ConnectAttemptEnded || !isLive(connection) { return connection.cancel() }
        if let refusal = error as? RelaySignallingError, case .refused(let code, _) = refusal, code == "quotaExceeded" {
            emit(.relayQuotaExceeded)
        }
        fail(Failure.describe(error), reason: FailureReason(error), cause: FailureCause(error))
    }

    /// The connection is up: says who this is. `wantsPairing` is advisory: the Mac decides, because only the Mac knows its own pin store.
    private func sayHello(on connection: ClientConnection, to target: Target) {
        // Before the hello goes out: the Mac can answer before `send` returns, and an answer that found the session still dialling was dropped, leaving the handshake to its deadline.
        let connected = take(.connected) { mac.presented(key: connection.observedServerKey) }
        guard connected.wasTaken else { return connection.cancel() }
        emit(.note("Connected over \(connection.negotiatedTLSVersion)"))
        announce(connected)
        armHandshakeDeadline()

        connection.send(Frame(kind: .connectionRole, payload: Data([ConnectionRole.control.rawValue])))
        let hostID = target.hostID
        let quiet = lock.withLock { options.isQuiet }
        let knowsHost = hostID.map { pins.pin(for: $0) != nil } ?? false
        connection.send(.clientHello, ClientHello(
            clientID: clientID,
            clientName: clientName,
            protocolVersion: ProtocolInfo.version,
            wantsPairing: !knowsHost,
            // Declared on every connection: it restrains the Mac, whose picture would otherwise land in a client that cannot read it.
            resumeSource: knowsHost ? resumeSource : nil,
            lostPairing: hostID != nil && !knowsHost ? true : nil,
            takesOver: knowsHost && takesOver ? true : nil,
            sessionRef: sessionRef,
            supportsDirectCandidates: quiet ? nil : true,
            supportsFrontmostApp: true,
            readsAgentThinking: true,
            readsWallpaper: quiet ? nil : true,
            acceptsFileOffers: true,
            readsHostSettings: quiet ? nil : true,
            skipsUnknownMessages: true
        ))
        coalescer.start()
    }

    // MARK: - Pairing

    /// `secret` is the one from the Mac's QR code; digits typed by hand have none, and the Mac then asks its own user.
    public func confirmPairing(accepted: Bool, secret: Data? = nil) {
        let (canConfirm, exchange) = lock.withLock { () -> (Bool, PairingExchange?) in
            guard case .awaitingUserConfirmation = lifecycle.state else { return (false, nil) }
            if accepted { _ = lifecycle.take(.personAccepted) }
            return (true, pairing)
        }
        guard canConfirm else { return }
        let proof = secret.flatMap { exchange?.proof(secret: $0) }
        connection()?.send(.pairConfirm, PairConfirm(accepted: accepted, proof: proof))

        guard accepted else {
            emit(.note("Pairing declined."))
            disconnect()
            return
        }
    }
}
