import Foundation
import PeeringKit
import Network
import RemoteCore
import os

let sessionLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

final class HostServer: @unchecked Sendable {
    let queue = DispatchQueue(label: "pl.dmq.peering.host.server")

    let identity: SelfSignedIdentity
    let device: DeviceIdentity
    let pins: PinStore

    let port: UInt16

    /// Like `quicListener`, `candidateObserver` and `reaper`: touched only on ``queue``, which ``start()`` waits on and ``stop(afterLiveActivitiesEnd:)`` hops to.
    private var listener: NWListener?
    /// The LAN's QUIC sessions, on UDP at the same port number as `listener`.
    var quicListener: QuicListener?
    /// QUIC sessions by their link, for a relay port that a LAN session later arrives through. Touched only on `queue`.
    var quicPeers: [ObjectIdentifier: WeakPeer] = [:]
    /// Offers the sessions this Mac's new addresses when its network changes.
    private var candidateObserver: NetworkChangeObserver?
    /// On `queue`: what the sessions were last told about this Mac's addresses.
    var lastAnnouncedCandidates: [String] = []
    let quicPortMapping = QuicPortMapping()

    /// Ends sessions whose client has stopped answering, so a dead connection cannot outlive it.
    var reaper: DispatchSourceTimer?

    /// Everything tracked per connection. Touched only on ``queue``.
    var connections = HostConnections()
    let callbacks = HostServerCallbacks()

    let terminalManager: TerminalSessionManager
    let agentManager: AgentSessionManager
    lazy var routineScheduler = AgentRoutineScheduler(sessions: agentManager)
    let previewProxy = PreviewProxyService()
    let presence = PhonePresenceRegistry()

    /// Keeps the phone's Live Activities moving while iOS has frozen the app.
    lazy var activityPublisher = HostLiveActivityPublisher(
        hostID: device.id,
        presence: { [presence] in presence.presence(of: $0) },
        observedChats: { [agentManager] in agentManager.liveActivityObservations(for: $0) },
        decisionsOnly: { AgentAlertPreferences.shared.decisionsOnly(for: $0) },
        send: { [weak self] push, done in
            guard let send = self?.callbacks.onActivityPush else { return done() }
            send(push, done)
        }
    )

    /// Answers an approval that belongs to a Claude Code hook in a terminal, not to a chat started from the phone.
    var externalApprovalResolver: (@Sendable (String, AgentApprovalDecision) -> Bool)? {
        get { agentManager.externalApprovals }
        set { agentManager.externalApprovals = newValue }
    }

    enum Failure: LocalizedError {
        case invalidPort(UInt16)
        case listenerFailed(String)

        var errorDescription: String? { message.englishText }

        var message: LocalizedStringResource {
            switch self {
            case .invalidPort(let port): "Port \(Int(port)) is not a usable TCP port."
            case .listenerFailed(let reason): "The listener could not start: \(reason)"
            }
        }
    }

    init(
        identity: SelfSignedIdentity,
        device: DeviceIdentity,
        pins: PinStore,
        port: UInt16 = ProtocolInfo.defaultPort
    ) {
        self.identity = identity
        self.device = device
        self.pins = pins
        self.port = port
        terminalManager = Self.makeTerminalManager(presence: presence, callbacks: callbacks)
        agentManager = Self.makeAgentManager(presence: presence, callbacks: callbacks)
    }

    // The bound port is reported through `.listening(port:)` rather than stored, which would race with the UI.

    // MARK: - Lifecycle

    var isListening: Bool { listener != nil }

    func allPushTokens() -> [String] {
        terminalManager.allPushTokens()
    }

    /// The relay's answer to a Live Activity push that was not sent.
    func activityPushRefused(_ reason: RelayActivityRefusal, requestId: String?) {
        activityPublisher.refused(reason, requestId: requestId)
    }

    func directPathChanged(_ kind: PathKind?) {
        activityPublisher.directPathChanged(kind)
    }

    /// For quitting: the cards are ended without stopping the listener, which the process exit takes down.
    func endLiveActivities(completion: @escaping @Sendable () -> Void) {
        activityPublisher.hostStopping(completion: completion)
    }

    /// Not to be called on ``queue``: it waits for it, so that a port that cannot be opened still throws here.
    func start() throws {
        try queue.sync { try startOnQueue() }
    }

    private func startOnQueue() throws {
        guard listener == nil else { return }
        FileDescriptorLimit.raise()
        wireManagers()
        let listener = try makeListener()
        // Advertised for the listener's whole life, a session or not: withdrawn while a phone was connected, the Mac dropped out of that same phone's Nearby list, its session read as relayed, and after a disconnect it stayed missing until the phone's browser noticed it come back.
        listener.service = bonjourService
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                emit(.listening(port: listener.port?.rawValue ?? port))
            case .waiting(let error):
                // Not a failure: the listener is kept and opens by itself once the network it waits for is there, which `.ready` then reports.
                sessionLog.error("the listener is waiting: \(String(describing: error), privacy: .public)")
                emit(.failed(verbatim: error.localizedDescription))
            case .failed(let error):
                // Not stopped from here: the model's stop() does it, and with it drops this server so Start works again.
                emit(.listenerFailed("\(error.localizedDescription)"))
            case .cancelled:
                emit(.stopped)
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        self.listener = listener
        listener.start(queue: queue)
        startQuicListener()
        startReaper()
    }

    /// Every session arrives over QUIC here: on the LAN at UDP on the TCP port's number, which Bonjour already advertises, and from the relay through the ports ``listenOverQuic(_:)`` attaches.
    private func startQuicListener() {
        do {
            let quic = try openQuicListener(QuicConfiguration(identity: identity), handlers: QuicListener.Handlers(
                onLink: { [weak self] link, relay in self?.awaitHandshake(of: link, relay: relay) },
                onRelayAdopted: { [weak self] link, relay in self?.adoptRelay(relay, for: link) },
                onRelayCarriedOverTCP: { HostTelemetry.error(.relayUDPBlocked, stage: .connection) },
                onRelayUnused: { HostTelemetry.error(.relayPhoneNeverArrived, stage: .connection) }
            ))
            quicListener = quic
            candidateObserver = NetworkChangeObserver { [weak self] in
                NATMappingCache.shared.invalidate()
                NATMappingCache.shared.refreshIfStale()
                self?.queue.async { self?.announceCandidatesAgain() }
            }
            NATMappingCache.shared.refreshIfStale()
            quicPortMapping.start(port: quic.localPort) { [weak self] in self?.queue.async { self?.announceCandidatesAgain() } }
        } catch {
            Analytics.failed(error, in: .network, context: ["operation": "start the QUIC listener"])
            reportQuicUnavailableOnLAN(error)
        }
    }

    /// Relayed sessions arrive here too, so a taken LAN port falls back to any free one. Phones on the LAN dial the advertised number, so to them the fallback is the failure it would have been, and it is reported as one.
    private func openQuicListener(_ configuration: QuicConfiguration, handlers: QuicListener.Handlers) throws -> QuicListener {
        let label = "pl.dmq.peering.host.quic"
        do {
            return try QuicListener(port: port, configuration: configuration, label: label, handlers: handlers)
        } catch {
            let fallback = try QuicListener(port: 0, configuration: configuration, label: label, handlers: handlers)
            sessionLog.error("UDP port \(self.port, privacy: .public) could not be opened for QUIC (\(String(describing: error), privacy: .public)); listening on \(fallback.localPort, privacy: .public) instead, which only relayed sessions reach")
            reportQuicUnavailableOnLAN(error)
            return fallback
        }
    }

    private func reportQuicUnavailableOnLAN(_ error: any Error) {
        emit(.failed("LAN sessions over QUIC are unavailable: \(error.localizedDescription)"))
    }

    private func makeListener() throws -> NWListener {
        let tls = try TLSConfig.serverOptions(identity: identity, queue: queue)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let parameters = NWParameters(tls: tls, tcp: tcp)
        // Without this a restart during development fails to bind for up to a minute.
        parameters.allowLocalEndpointReuse = true

        guard let endpoint = NWEndpoint.Port(rawValue: port) else {
            throw Failure.invalidPort(port)
        }
        do {
            return try NWListener(using: parameters, on: endpoint)
        } catch {
            Analytics.failed(error, in: .network)
            throw Failure.listenerFailed(error.localizedDescription)
        }
    }

    /// `afterLiveActivitiesEnd` runs once the end events for the phones' cards have left, or after a short timeout, on no particular thread; the relay link is closed from it so they are not cut off.
    func stop(afterLiveActivitiesEnd: @escaping @Sendable () -> Void = {}) {
        activityPublisher.hostStopping(completion: afterLiveActivitiesEnd)
        routineScheduler.stop()
        // Strong capture: HostModel drops the server right after stop(), and a weak capture would skip
        // listener?.cancel(), leaving the port held so the next start() cannot bind.
        queue.async { [self] in
            reaper?.cancel()
            reaper = nil
            listener?.cancel()
            listener = nil
            // Closed only after the sessions' goodbyes have left: cancelling it drops every QUIC connection at once, and the phones retried a Mac that had stopped on purpose.
            let quic = quicListener
            quicListener = nil
            queue.asyncAfter(deadline: .now() + 0.6) { quic?.cancel() }
            candidateObserver?.cancel()
            candidateObserver = nil
            quicPortMapping.stop()
            HostSessionFacts.shared.hostStopped()
            for session in connections.sessions { session.endBecauseHostStopped() }
            for peer in connections.takeAllVideo() { peer.cancel() }
            for tunnel in connections.takePendingTunnels() { tunnel.bridge.cancel() }
            // A relayed session's goodbye travels through its bridge; cancelling now would drop it and the phone would read a network drop.
            queue.asyncAfter(deadline: .now() + 1) { [self] in
                let remaining = connections.takeAllSessionsAndActiveTunnels()
                for session in remaining.sessions { session.cancel() }
                for tunnel in remaining.tunnels { tunnel.bridge.cancel() }
            }
        }
    }

    /// Revokes every client and ends the sessions they have open: a pin removed under a live session would otherwise leave it running.
    func unpairAll() -> Bool {
        guard pins.removeAll() else { return false }
        HostSessionFacts.shared.allForgotten()
        queue.async { [weak self] in
            self?.connections.sessions.forEach { $0.cancel() }
        }
        return true
    }

    /// Revokes one client and ends any session it already has open.
    func unpair(clientID: String) -> Bool {
        guard pins.remove(peerID: clientID) else { return false }
        HostSessionFacts.shared.forgotten(clientID: clientID)
        disconnect(clientID: clientID)
        return true
    }

    func disconnect(clientID: String) {
        queue.async { [weak self] in
            guard let self else { return }
            for session in connections.sessions where session.clientID == clientID {
                session.cancel()
            }
        }
    }

    var pairedClientIDs: [String] { pins.peerIDs }

    // MARK: - Advertising

    private var bonjourService: NWListener.Service {
        NWListener.Service(
            name: device.name,
            type: ProtocolInfo.bonjourServiceType,
            txtRecord: NWTXTRecord([
                ProtocolInfo.TXTRecordKey.deviceID: device.id,
                ProtocolInfo.TXTRecordKey.deviceName: device.name,
                ProtocolInfo.TXTRecordKey.protocolVersion: String(ProtocolInfo.version),
            ])
        )
    }
}
