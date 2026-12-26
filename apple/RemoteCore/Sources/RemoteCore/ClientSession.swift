#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation
import Network
import Security
import os

let clientSessionLog = Logger(subsystem: "pl.dmq.peering", category: "session")

/// The client half of the Peering protocol: connect, authenticate, and stay usable.
/// Two sockets, always. ``control`` carries the handshake, commands, and the catalog;
/// ``video`` carries nothing but encoded pictures. A single stream would put a keyframe in front
/// of the next mouse move.
public final class ClientSession: @unchecked Sendable {

    public var datagramCounts: DatagramCounts {
        lock.withLock {
            DatagramCounts(
                received: videoDatagrams?.receivedDatagrams ?? 0,
                fromPeer: videoDatagrams?.receivedFromPeer ?? 0,
                refused: datagramFailures,
                pictures: picturesFromPeer
            )
        }
    }

    // MARK: - Configuration held for the session's life

    let identity: SelfSignedIdentity
    let clientID: String
    let clientName: String
    let pins: ClientPinStore
    let onEvent: @Sendable (Event) -> Void

    /// The command queue, reused across reconnects so a gesture in flight is not stranded. Its sink reads the current control connection under the lock.
    let coalescer: CommandCoalescer

    // MARK: - State, all under `lock`

    let lock = NSLock()
    let previewRequests = PreviewRequestTable()
    var _phase: Phase = .idle
    var _failureReason: FailureReason?
    var _failureCause: FailureCause?
    var control: ClientConnection?
    var video: ClientConnection?
    var videoConnectTask: Task<Void, Never>?
    /// The wait before the next attempt at `video`, when armed. See ``VideoReconnectLadder``.
    var videoReconnectTask: Task<Void, Never>?
    var videoReconnectLadder = VideoReconnectLadder()
    /// Whether this client wants a picture at all. Set by `.setVideoEnabled`: a client that asked the Mac to stop capturing must not open the socket that restarts it.
    var wantsPicture = true
    /// Set by ``forgetPushTokenQuietly(on:timeout:)`` before the dial: this connection shows and registers nothing.
    var isQuiet = false
    /// Set while the app has told the Mac it left the foreground: the Mac stops the picture on purpose, which the transport watch must not read as a blocked path.
    var clientNotice = ClientStateNotice()
    var clientBackgrounded: Bool { clientNotice.sent }
    var relayProxy: RelayControlProxy?
    /// The independent streams, once both ends agreed to them at `ready`. See ``StreamID``.
    var streams: StreamTransport?
    /// Whether the hello said this client can use streams: only a relayed connection, where the lane exists to carry them.
    var streamsAdvertised = false
    /// Changes whenever a control attempt begins or ends. Work resumed from an `await` must
    /// still carry this value before it is allowed to install a relay proxy or send a hello.
    var connectGeneration: UInt64 = 0
    var usesRelayedSingleStream = false
    var _serverHello: ServerHello?
    var _catalog: CaptureCatalog?
    var _serverKey: Data?
    var state: HandshakeState = .idle
    var pingTask: Task<Void, Never>?
    /// The pings in flight and their window; the rules live in ``PingLedger`` and ``LatencyWindow`` so tests can drive timing.
    var pingLedger = PingLedger()
    var latency = LatencyWindow(length: ClientSession.latencyWindow)

    var videoWatchTask: Task<Void, Never>?
    var fallbackPolicy = VideoFallbackPolicy()
    var pictureWatchdog = PictureWatchdog()
    var configWatch = VideoConfigWatch()
    var hasVideoConfig = false
    var lastPictureAt: TimeInterval?
    /// Of the connection that was live at the end: `becomeReady` starts it again.
    var videoDelivery = VideoDeliveryRecord()
    var lastControlReplyAt: TimeInterval?
    var readyAt: TimeInterval?
    /// For ``FailureDiagnosis``.
    var connectStage: ConnectStage = .resolving
    var connectStartedAt: TimeInterval?
    var _millisecondsToReady: Int?
    var _failureDiagnosis: FailureDiagnosis?
    /// When the silence watchdog last ran, and when it last found the app had been frozen. Both are `ControlSilence`'s inputs and reset with the reply time.
    var lastSilenceCheckAt: TimeInterval?
    var silenceRestartedAt: TimeInterval?
    var reportedStall = false
    /// The last answer to a ping on the datagram path: proof the route carries both ways, whatever the control channel is waiting on.
    var lastPathReplyAt: TimeInterval?

    /// The rule that turns a silent control channel into a failure. See ``ControlSilence``. Nothing else reports it: a dead path leaves the picture frozen while every layer waits for an error.
    static let controlSilence = ControlSilence()
    /// Chunks in from the control channel, pictures out. Only fed from the control lane: the preferred transport carries whole frames.
    var videoChunks = VideoChunkReassembler()
    /// Chunks for the clipboard, kept apart from the lane above: both number frames from one, so a shared assembler would discard the other's partial frame.
    var clipboardChunks = ClipboardTransfer.reassembler()
    var clipboardFrameID: UInt32 = 0
    var _videoFallbackEnabled = true
    var announcedTransport: VideoTransport = .primary

    var relaySession: RelaySession?
    /// Whether this session wants the relay's datagram path and has not opened it yet. Opened when the Mac's stream description arrives: earlier races the Mac's first config against the key and starts the picture black.
    var wantsVideoDatagrams = false
    var videoDatagrams: VideoDatagramSocket?
    var directPathTask: Task<Void, Never>?
    /// The QUIC session's path mover, for the Mac's address announcements; ended with ``directPathTask``.
    var quicDirectPath: QuicDirectPath?
    /// Where the Mac said it can be reached on its own network, kept for a mover started later (a session carried onto the relay).
    var announcedCandidates: DirectCandidates?
    /// What this phone last told the Mac about its own addresses.
    var sentCandidates: [String]?
    /// Set while a LAN session is being carried onto the relay, so a second network change does not start another.
    var carryingOver = false
    /// When the last carry-over began; a move in progress gets a window before silence counts against the session.
    var moveStartedAt: TimeInterval?
    /// When a carry-over's path onto the relay validated. See ``CarryOverPolicy/moveWentUnanswered(movedAt:restartedAt:lastReplyAt:now:)``.
    var carriedOntoRelayAt: TimeInterval?
    /// When the path last moved from the relay onto a direct one. See ``CarryOverPolicy/answerAfterDirectMove``.
    var movedOffRelayAt: TimeInterval?
    /// A carry-over not yet reported. See ``HandoverReport``.
    var pendingHandover: HandoverReport.Pending?
    /// A relay allocation asked for ahead of a carry-over and not bound yet. See ``prepareRelayRoute()``.
    var preparedRelay: (session: RelaySession, at: TimeInterval)?
    var preparingRelay = false
    var _relayAccess: RelayAccess?
    var _relayRoutes = RelayRoutes.live
    /// Bumped by ``restartDirectPath()``; the probe loop restarts its schedule when it sees a new value.
    var directPathRestarts = 0
    /// The last path reported to the owner. Seeded with `.relay` since every session starts there.
    var reportedPath: PathKind = .relay
    /// What ``reportedPath`` stands for until a mover reports one: only a relay dial starts on the relay.
    var dialledPath: PathKind = .relay

    var reportedDirectPath: DirectPath = .notTried
    /// The key, replay window and reassembler, set when the Mac answers ``MessageKind/videoKeyRequest``. Datagrams before that cannot be opened.
    var videoOpener: VideoDatagramOpener?

    /// Seals what this end puts on the datagram lane. One instance per session is a safety property: the counter is the ChaChaPoly nonce, so two sealers from one secret would reuse nonces.
    var videoSealer: VideoDatagramSealer?

    var pathPingLedger = PingLedger()
    var inputRoute = DirectInputRoute()
    var directInputSequence: UInt32 = 0
    /// When something last arrived straight from the Mac, so a path that has gone quiet stops carrying input.
    var lastPeerDatagramAt: TimeInterval?
    var pathLatency = LatencyWindow(length: ClientSession.latencyWindow)
    var lanePingTask: Task<Void, Never>?

    var datagramFailures = 0
    var reportedDatagramFailure = false
    /// Pictures that arrived whole from the peer. A picture is about a hundred datagrams and completes only if every one lands, so 1% loss delivers about a third of pictures while the other counters climb.
    var picturesFromPeer = 0

    /// Whether this session's video could travel a path a network can block. Set by the caller from the kind of connection: a Bonjour Mac is on this network, while relay and typed-in addresses cross networks nobody controls.
    public var videoFallbackEnabled: Bool {
        get { lock.withLock { _videoFallbackEnabled } }
        set { lock.withLock { _videoFallbackEnabled = newValue } }
    }

    public var resumeSource: CaptureSource? {
        get { lock.withLock { _resumeSource } }
        set { lock.withLock { _resumeSource = newValue } }
    }
    var _resumeSource: CaptureSource?

    /// Asks the Mac to displace the phone that is using it. Honoured only for a Mac this device has paired with, and set for one attempt: the person chose it.
    public var takesOver: Bool {
        get { lock.withLock { _takesOver } }
        set { lock.withLock { _takesOver = newValue } }
    }
    var _takesOver = false

    /// Sent in the hello so the Mac can tag its own events with the phone's. See ``ClientHello/sessionRef``.
    public var sessionRef: String? {
        get { lock.withLock { _sessionRef } }
        set { lock.withLock { _sessionRef = newValue } }
    }
    var _sessionRef: String?

    /// The device ID a first pairing was dialled by, checked against the Mac's answer.
    var pairingHostID: String?

    var ephemeral: P256.KeyAgreement.PrivateKey?
    var nonce: Data?
    var pairingTranscript: PairingTranscript?
    var remoteCommitment: Data?

    /// Where the handshake has got to; finer than ``Phase``.
    enum HandshakeState {
        case idle
        case awaitingServerHello
        case awaitingServerCommit
        case awaitingServerReveal
        case awaitingUserConfirmation
        case awaitingPairResult
        case ready
        case failed
    }

    public init(
        identity: SelfSignedIdentity,
        clientID: String,
        clientName: String,
        pins: ClientPinStore = .standard,
        onEvent: @escaping @Sendable (Event) -> Void
    ) {
        self.identity = identity
        self.clientID = clientID
        self.clientName = clientName
        self.pins = pins
        self.onEvent = onEvent

        // `self` cannot be captured before initialisation ends, so the coalescer reads through a box filled in afterwards.
        let box = ConnectionBox()
        coalescer = CommandCoalescer(sink: { command in box.send(command) })
        box.attach(self)
    }

    deinit {
        pingTask?.cancel()
        videoWatchTask?.cancel()
        directPathTask?.cancel()
        lanePingTask?.cancel()
        videoConnectTask?.cancel()
        videoReconnectTask?.cancel()
        video?.cancel()
        videoDatagrams?.cancel()
        control?.cancel()
        relayProxy?.cancel()
        streams?.stop()
        coalescer.stop()
    }

    final class ConnectionBox: @unchecked Sendable {
        private let lock = NSLock()
        private weak var session: ClientSession?

        func attach(_ session: ClientSession) { lock.withLock { self.session = session } }

        func send(_ command: RemoteCommand) {
            lock.withLock { session }?.sendNow(command)
        }
    }

    // MARK: - Observable state

    public var phase: Phase { lock.withLock { _phase } }
    /// Set with ``Phase/failed(_:)`` and cleared when a new connection begins.
    public var failureReason: FailureReason? { lock.withLock { _failureReason } }
    /// What to tell the person, from a closed set, when the failure has a wording that needs no names or numbers. Set and cleared with ``failureReason``.
    public var failureCause: FailureCause? { lock.withLock { _failureCause } }
    public var failureDiagnosis: FailureDiagnosis? { lock.withLock { _failureDiagnosis } }
    /// From the dial to ``Phase/ready``, `nil` before the session is ready.
    public var millisecondsToReady: Int? { lock.withLock { _millisecondsToReady } }
    public var serverHello: ServerHello? { lock.withLock { _serverHello } }
    public var videoDeliveryRecord: VideoDeliveryRecord { lock.withLock { videoDelivery } }
    public var catalog: CaptureCatalog? { lock.withLock { _catalog } }
    public var serverKey: Data? { lock.withLock { _serverKey } }
    public var isReady: Bool { lock.withLock { state == .ready } }

    // MARK: - Helpers

    func connection() -> ClientConnection? { lock.withLock { control } }

    func emit(_ event: Event) { onEvent(event) }

    static func randomBytes(_ count: Int) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else {
            throw Failure.identity("no secure random")
        }
        return Data(bytes)
    }
}

extension ClientConnection {
    /// Read from the connection rather than remembered, so a Bonjour endpoint keeps the interface the host was discovered on.
    var remoteEndpoint: NWEndpoint? { currentEndpoint }
}
