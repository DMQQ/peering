import CryptoKit
import Foundation
import PeeringKit
import Network
import PeeringKit
import RemoteCore
import Security
import os

let hostSessionLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

final class HostSession: @unchecked Sendable {
    /// Commands and catalogs are small; anything approaching this is a bug or an attack.
    static let maxControlPayload = ProtocolInfo.maxControlPayload

    enum State {
        case awaitingRole
        case awaitingHello
        case awaitingClientCommit
        case awaitingClientReveal
        case awaitingConfirmation
        case awaitingApproval
        case ready
        case failed
    }

    enum SessionError: LocalizedError {
        case unexpectedFirstFrame(MessageKind)
        case unexpectedMessage(MessageKind)
        case protocolMismatch(client: UInt16, host: UInt16)
        case malformedPayload(MessageKind, any Error)
        case oversizedPayload(MessageKind, bytes: Int)
        /// A hello whose client ID or name is past ``ControlPayloadSize/identifierLimit``.
        case oversizedIdentifier
        case clientKeyMismatch(clientID: String)
        case anotherDeviceConnected
        case commitmentMismatch
        case noPeerCertificate
        case randomFailure

        var errorDescription: String? { message.englishText }

        var message: LocalizedStringResource {
            switch self {
            case .unexpectedFirstFrame(let kind):
                "Expected a connection-role frame first, got \(String(describing: kind))."
            case .unexpectedMessage(let kind):
                "Received \(String(describing: kind)) at this point in the handshake."
            case .protocolMismatch(let client, let host):
                "Client speaks protocol v\(Int(client)), this host speaks v\(Int(host))."
            case .malformedPayload(let kind, let error):
                "Malformed \(String(describing: kind)) payload: \(String(describing: error))"
            case .oversizedPayload(let kind, let bytes):
                "The \(String(describing: kind)) message was \(bytes) bytes, larger than this Mac accepts."
            case .oversizedIdentifier:
                "The device's name or identifier is too long."
            case .clientKeyMismatch(let clientID):
                "A client claiming to be \(clientID) presented a different key."
            case .anotherDeviceConnected:
                "Another device is already connected to this Mac. Disconnect it first."
            case .commitmentMismatch:
                "Pairing commitment did not match the revealed value."
            case .noPeerCertificate:
                "Peer presented no certificate, so it cannot be identified."
            case .randomFailure:
                "Could not obtain secure random bytes."
            }
        }
    }

    /// Names this connection where a client name would not do: two devices can share one.
    let id = UUID()
    let connection: PeerConnection
    let identity: SelfSignedIdentity
    let device: DeviceIdentity
    let pins: PinStore
    let emit: @Sendable (HostEvent) -> Void

    let arrivedThroughRelay: Bool

    /// Where it connected from, for the limits on connections that have not authenticated.
    let address: String

    /// What this client has pressed and not released, so leaving can release exactly that.
    var heldInput = HeldInputLedger()

    /// Asks whether this client may join while others are connected: false when another device is present.
    var admitsClient: (@Sendable (String, Bool) -> Bool)?
    /// Asks for the Mac's one unauthenticated pairing prompt; nil when granted.
    var claimPairingPrompt: (@Sendable () -> PairingGate.Refusal?)?
    /// Gives the prompt back; whether this session was holding it.
    var releasePairingPrompt: (@Sendable () -> Bool)?

    var onCommand: (@Sendable (RemoteCommand) -> Void)?
    var onVideoConnection: (@Sendable (PeerConnection) -> Void)?
    /// Used by relayed sessions that temporarily carry video on the control stream. Invoked only
    /// after the same pin/SAS authorization required by a normal video connection.
    var onAuthorized: (@Sendable (PeerConnection) -> Void)?
    var onVideoTransportRequest: (@Sendable (VideoTransportRequest) -> Void)?
    var onVideoKeyRequest: (@Sendable () -> Data?)?

    var onVideoEnabled: (@Sendable (Bool) -> Void)?

    var onClientBackground: (@Sendable (Bool) -> Void)?
    /// The Live Activity push tokens the phone holds. Called only for an authorized session.
    var onActivityToken: (@Sendable (ActivityTokenPayload) -> Void)?

    /// What the client said it decodes, or nil when it did not say. Called once, as soon as the hello is read.
    var onVideoCodecsDeclared: (@Sendable ([String]?) -> Void)?

    /// Answers through `reply` once the pasteboard has been read, on whatever thread that happens on; nil sends nothing.
    var onRequestClipboard: (@Sendable (@escaping @Sendable (ClipboardPayload?) -> Void) -> Void)?
    /// Calls `done` once the pasteboard has been written.
    var onReceiveClipboard: (@Sendable (ClipboardPayload, @escaping @Sendable () -> Void) -> Void)?
    var clipboardWritesInFlight = 0
    var commandsHeldForClipboard: [(Frame, Bool)] = []
    static let maxCommandsHeldForClipboard = 64
    /// Terminal requests are routed only after this session reaches the authenticated state.
    var onTerminalRequest: (@Sendable (TerminalRequest, @escaping @Sendable (TerminalEvent) -> Void) -> Void)?
    var onAgentRequest: (@Sendable (AgentRequest, @escaping @Sendable (AgentEvent) -> Void) -> Void)?
    var onPreviewRequest: (@Sendable (PreviewProxyCommand, @escaping @Sendable (PreviewProxyEvent) -> Void) -> Void)?

    /// Like everything mutable here, read and written only on the connection's queue. A send entered from another thread goes through ``onConnectionQueue(_:)`` first.
    var state: State = .awaitingRole
    var lastPingAt: ContinuousClock.Instant?
    var clientID = ""
    var clientName = String(localized: "Unknown device")
    var peerPublicKey: Data?
    /// Whether the client probes addresses announced on the datagram lane. Read when it asks for that lane.
    var clientSupportsDirectCandidates = false
    var clientSupportsStreams = false
    var clientSupportsFrontmostApp = false
    var clientReadsAgentThinking = false
    var clientReadsWallpaper = false
    var clientReadsHostSettings = false
    var clientAcceptsFileOffers = false
    /// Whether the phone said it steps over what it has no name for (``ClientHello/skipsUnknownMessages``); false until its hello is read.
    /// The rule for a sender: a new event or frame kind may go without a capability guard only to a phone with this set, and one the Mac needs acted on keeps its guard.
    var peerSkipsUnknownMessages = false
    /// What a newer phone sent that this session stepped over, so each costs one line.
    var skipLog = WireSkipLog()
    /// Held until the session is authorized, so a stranger's hello reaches nothing outside this session.
    var declaredVideoCodecs: [String]?
    /// Set for a relayed connection: where this session's streams meet the lane built for it.
    var streamLink: StreamLaneLink?
    var streams: StreamTransport?
    /// Whether `.clientConnected` has been emitted, so a disconnect is only ever reported
    /// for a connection the UI was told about in the first place.
    var announced = false
    /// The hello of a device that is still pairing, kept to announce it once it has paired.
    var helloAwaitingPairing: ClientHello?

    var clipboardChunks = ClipboardTransfer.reassembler()
    var clipboardFrameID: UInt32 = 0

    /// When the last frame arrived from this client, and what stops a session outliving its peer.
    var lastHeard = DispatchTime.now()

    /// What the client said about being in the background, and the picture decision that follows from it.
    var pictureState = ClientPictureState()

    /// Terminal output and agent events for a client that is away. See ``ClientOutputGate``.
    let outputGate = ClientOutputGate()

    /// The control stream has more waiting to go out than the phone is taking (true), or has caught up (false).
    var onBackPressure: (@Sendable (Bool) -> Void)?

    /// How long this session may stay silent: longer once the client said it left the foreground.
    var silenceLimit: TimeInterval {
        SessionSilenceLimits.limit(isAuthorized: isAuthorized, clientInBackground: pictureState.inBackground, viaRelay: arrivedThroughRelay)
    }

    var silence: TimeInterval {
        Double(DispatchTime.now().uptimeNanoseconds - lastHeard.uptimeNanoseconds) / 1_000_000_000
    }

    /// Devices this session displaces once it is authorised, decided at the hello and carried out only when pairing (if any) has succeeded.
    var rivalsToEvict: [String] = []

    var closedByHost = false
    /// Ended because the client went quiet. That is a phone iOS froze, not a session the Mac chose to close.
    var endedForSilence = false
    /// Only for the line that says why the connection ended.
    var saidGoodbye = false

    /// Tells this connection apart from another of the same phone in the presence book.
    let sessionID = UUID()

    var isAwaitingApproval: Bool { state == .awaitingApproval }
    var isAwaitingConfirmation: Bool { state == .awaitingConfirmation }

    // Pairing ephemerals: per attempt, never persisted.
    var localEphemeral: P256.KeyAgreement.PrivateKey?
    var localNonce: Data?
    var remoteCommitment: Data?
    var remoteEphemeralPublicKey: Data?
    var remoteNonce: Data?
    var pairingTranscript: PairingTranscript?
    var pairingSecret = Data()

    init(
        connection: PeerConnection,
        identity: SelfSignedIdentity,
        device: DeviceIdentity,
        pins: PinStore,
        arrivedThroughRelay: Bool,
        address: String,
        emit: @escaping @Sendable (HostEvent) -> Void
    ) {
        self.connection = connection
        self.identity = identity
        self.device = device
        self.pins = pins
        self.arrivedThroughRelay = arrivedThroughRelay
        self.address = address
        self.emit = emit
    }

    func start() {
        connection.limitFrames(to: PreAuthAdmission.maximumFrameBeforeReady)
        connection.start(
            onFrame: { [weak self] frame in self?.handle(frame) },
            onClose: { [weak self] error in self?.connectionClosed(error) },
            onBackPressure: { [weak self] change in self?.onBackPressure?(change == .backedUp) }
        )
    }

    private func connectionClosed(_ error: Error?) {
        logEnding(error)
        if releasePairingPrompt?() == true { emit(.pairingAbandoned(sessionID: id)) }

        // Same serial queue as `handle`, so `state` is safe here. A close after our own `fail` would
        // show its "Operation canceled" in the UI as a second, unrelated problem.
        if let error, state != .failed, !closedByHost {
            emit(.failed("Connection ended: \(error.localizedDescription)"))
        }

        // Only if announced, or a failure before the hello reads "Unknown device disconnected".
        if error != nil, announced { HostSessionFacts.shared.connectionFailed(clientID: clientID) }
        if announced {
            emit(.clientDisconnected(clientID: clientID, clientName: clientName))
        }

        stopStreams()
        onEnded.fire()
    }

    func cancel() {
        closedByHost = true
        stopStreams()
        connection.cancel()
    }

    /// Tells the client hosting stopped, then closes, so it does not mistake this for a drop.
    func endBecauseHostStopped() {
        closedByHost = true
        sendThenClose(.error, ErrorPayload(code: ErrorPayload.hostStoppedCode, message: "Hosting stopped on this Mac."))
    }

    /// Called once, on the server queue, when this session's connection is gone, and released then: it holds this
    /// session strongly, and kept after it ran it held every ended session, its connection and buffers for good.
    var onEnded = OneShotCallback()

    var isAuthorized: Bool {
        if case .ready = state { return true }
        return false
    }

    /// Stays true after a failure, which `isAuthorized` does not: a session that was ready and then failed still has a Live Activity to end.
    var wasAuthorized = false

    /// Whether this connection asked for the video role and was handed to the video pipeline.
    var isVideoConnection = false

    // MARK: - Messages to the client

    var lastSentCatalog: CaptureCatalog?

    func sendCatalog(_ catalog: CaptureCatalog) {
        guard isAuthorized else { return }
        guard catalog != lastSentCatalog else { return }
        if lastSentCatalog == nil, !catalog.installedApplications.isEmpty {
            send(MessageKind.catalog, catalog.withoutInstalledApplications)
        }
        lastSentCatalog = catalog
        send(MessageKind.catalog, catalog)
    }
}
