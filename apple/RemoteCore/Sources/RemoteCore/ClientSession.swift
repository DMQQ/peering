import Foundation
import Network
import Security
import os

let clientSessionLog = Logger(subsystem: "pl.dmq.peering", category: "session")

/// The client half of the Peering protocol: connect, authenticate, and stay usable.
/// One session is one dial: once ``connect(to:timeout:)`` has been called it never dials again, and a new dial takes a new session.
/// One QUIC connection, ``control``, carries the handshake, commands and the catalog on its streams and the picture and sound as datagrams.
/// What it reports is read in order from ``events``; see ``ClientSession+Events``.
public final class ClientSession: @unchecked Sendable {

    // MARK: - Configuration held for the session's life

    let identity: SelfSignedIdentity
    let clientID: String
    let clientName: String
    let pins: ClientPinStore
    let onEvent: @Sendable (Event) -> Void
    /// Everything the session reports except the frames of the picture and the sound, in the order it was reported: what arrived in the order it arrived, and each phase in the order the session passed through them.
    /// The Mac's own order holds within one stream of the wire (a shell's traffic, a chat's), not between two of them.
    /// For one reader. It holds what has not been read, and ends once the session is disconnected or released.
    public let events: AsyncStream<Event>
    let eventQueue: AsyncStream<Event>.Continuation

    /// The command queue. Its sink reads the control connection under the lock.
    let coalescer: CommandCoalescer
    let previewRequests = PreviewRequestTable()

    // MARK: - State, all under `lock`

    let lock = NSLock()
    /// Where the session is in its life. Changed only by ``ClientLifecycle/take(_:)``; the phase and the stage are read off it.
    var lifecycle = ClientLifecycle()
    var control: ClientConnection?
    var tasks = AttemptTasks()
    var options = Options()
    var dial = DialFacts()
    var mac = ReachedMac()
    /// Nil outside a first pairing, and dropped when the session ends: it holds an ephemeral private key.
    var pairing: PairingExchange?
    var liveness = ControlLiveness()
    var picture = PictureState()
    var clipboard = ClipboardExchange()
    var path = PathState()
    var relayMove = RelayMove()
    /// Set while the app has told the Mac it left the foreground: the Mac stops the picture on purpose, which the transport watch must not read as a blocked path.
    var clientNotice = ClientStateNotice()
    var clientBackgrounded: Bool { clientNotice.sent }
    /// Set with ``Phase/failed(_:)``, once.
    var failure: FailureRecord?
    var skipLog = WireSkipLog()
    /// Woken by each phase the session announces while ``forgetPushTokenQuietly(on:timeout:)`` waits for its dial to come out.
    var phaseWatch: AsyncStream<Void>.Continuation?

    /// - Parameter onEvent: called with every event at once, on whichever thread reported it. It is where the picture and the sound are taken, which cannot wait behind anything; between threads it promises no order, which is what ``events`` is for.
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
        (events, eventQueue) = AsyncStream.makeStream(of: Event.self)

        // `self` cannot be captured before initialisation ends, so the coalescer reads through a box filled in afterwards.
        let box = ConnectionBox()
        coalescer = CommandCoalescer(sink: { command in box.send(command) })
        box.attach(self)
    }

    deinit {
        for task in tasks.takeAll() { task.cancel() }
        control?.cancel()
        coalescer.stop()
        eventQueue.finish()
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

    public var phase: Phase { lock.withLock { lifecycle.phase } }
    public var isReady: Bool { lock.withLock { lifecycle.isReady } }
    public var failureReason: FailureReason? { lock.withLock { failure?.reason } }
    /// What to tell the person, from a closed set, when the failure has a wording that needs no names or numbers.
    public var failureCause: FailureCause? { lock.withLock { failure?.cause } }
    public var failureDiagnosis: FailureDiagnosis? { lock.withLock { failure?.diagnosis } }
    /// From the dial to ``Phase/ready``, `nil` before the session is ready.
    public var millisecondsToReady: Int? { lock.withLock { dial.millisecondsToReady } }
    public var serverHello: ServerHello? { lock.withLock { mac.hello } }
    /// Whether the Mac said it steps over what it has no name for (``ServerHello/skipsUnknownMessages``); false until its hello is read.
    /// The rule for a sender: a new command, request or frame kind may go without a capability guard only to a Mac with this set, and one the sender needs carried out keeps its guard.
    public var peerSkipsUnknownMessages: Bool { lock.withLock { mac.hello?.skipsUnknownMessages == true } }
    public var catalog: CaptureCatalog? { lock.withLock { mac.catalog } }
    public var serverKey: Data? { lock.withLock { mac.key } }
    /// Of the connection that was live at the end.
    public var videoDeliveryRecord: VideoDeliveryRecord { lock.withLock { picture.delivery } }

    // MARK: - Helpers

    func connection() -> ClientConnection? { lock.withLock { control } }

    static func randomBytes(_ count: Int) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else {
            throw Failure.identity("no secure random")
        }
        return Data(bytes)
    }
}
