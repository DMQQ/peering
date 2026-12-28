import Foundation
import os

private let linkLog = Logger(subsystem: "pl.dmq.peering", category: "quic")

/// A Peering session's whole transport over QUIC, shaped like the framed TLS connections it replaces: frames in through ``send(_:)``, frames out through ``onFrame``, the peer's key for the pin check, and one ``onClose``.
///
/// `@unchecked Sendable`: callbacks are guarded by `lock`; the carrier and session are themselves safe to call from any thread.
public final class QuicFrameLink: @unchecked Sendable {
    let carrier: Carrier
    /// Owned when the link has a socket of its own, so the socket lives as long as the link.
    let endpoint: QuicEndpoint?
    let lock = NSLock()
    var session: QuicSession?
    /// Held here because the session is made by the first packet; applied to it then and on every change.
    private var frameLimit = FrameDecoder.maxFrameLength
    private var _onFrame: (@Sendable (Frame) -> Void)?
    private var _onClose: (@Sendable (String?) -> Void)?
    /// Set only at the dial. See ``Handlers``.
    private var _onEnded: (@Sendable (QuicConnection.Ending) -> Void)?
    private var _onEstablished: (@Sendable () -> Void)?
    private var announcedEstablished = false
    private var reportedClosed = false
    /// The link closed with no close handler set: the next one set is owed the news.
    private var closeUnheard = false
    /// Splits the bytes handed to ``send(bytes:completion:)``, which may cut a frame in two. Nil once they stopped being frames.
    var outgoingDecoder: FrameDecoder? = FrameDecoder()
    /// Frames sent before the first packet created the session; sent the moment it exists.
    private var early: [(frame: Frame, completion: QuicSession.Completion?)] = []

    /// Frames that arrived before anything listened, handed over the moment ``onFrame`` is set: on a LAN the phone's first frames ride the packets that finish the handshake, ahead of the Mac attaching its session.
    private(set) var undelivered: [Frame] = []
    /// A stranger who has not said hello yet must not fill memory.
    static let undeliveredLimit = (frames: 64, bytes: 256 * 1024)

    public var onFrame: (@Sendable (Frame) -> Void)? {
        get { lock.withLock { _onFrame } }
        set {
            let owesHeldFrames = lock.withLock { () -> Bool in
                _onFrame = newValue
                return newValue != nil && !undelivered.isEmpty
            }
            // On the queue and through `handOver`, as an arriving frame goes: handed to `newValue` from here, the held frames landed behind one that arrived before this block ran.
            if owesHeldFrames { carrier.queue.async { [self] in handOver(nil) } }
        }
    }

    /// The reason, when the peer or quiche gave one. Called once.
    public var onClose: (@Sendable (String?) -> Void)? {
        get { lock.withLock { _onClose } }
        set {
            // A Mac too busy to start the session in time set this on a dead link, never heard, and kept that phone's session for good.
            let owed = lock.withLock { () -> Bool in
                guard reportedClosed else {
                    _onClose = newValue
                    return false
                }
                defer { if newValue != nil { closeUnheard = false } }
                return closeUnheard && newValue != nil
            }
            guard owed, let newValue else { return }
            carrier.queue.async { newValue(nil) }
        }
    }

    /// Once the handshake is done and the peer's certificate is known.
    public var onEstablished: (@Sendable () -> Void)? {
        get { lock.withLock { _onEstablished } }
        set { lock.withLock { _onEstablished = newValue } }
    }

    /// Path changes quiche reported, on the carrier's queue.
    public var onPathEvent: (@Sendable (QuicConnection.PathEvent) -> Void)? {
        get { lock.withLock { _onPathEvent } }
        set { lock.withLock { pathEventOwner += 1; _onPathEvent = newValue } }
    }
    private var _onPathEvent: (@Sendable (QuicConnection.PathEvent) -> Void)?
    private var pathEventOwner = 0

    /// For a handler whose owner may be replaced: the old owner's late `clearPathEvent` must not erase its successor's handler, which left a session on a dead path.
    public func installPathEvent(_ handler: @escaping @Sendable (QuicConnection.PathEvent) -> Void) -> Int {
        lock.withLock {
            pathEventOwner += 1
            _onPathEvent = handler
            return pathEventOwner
        }
    }

    public func clearPathEvent(installedAs owner: Int) {
        lock.withLock { if pathEventOwner == owner { _onPathEvent = nil } }
    }

    /// What a waiting send is told when the connection ends before quiche took its bytes.
    public struct Closed: Error {}

    /// Where the peer's first packet came from, for a link a listener accepted. Admission limits count attempts per address.
    public let peerAddress: QuicAddress?

    init(carrier: Carrier, peerAddress: QuicAddress) {
        self.carrier = carrier
        self.peerAddress = peerAddress
        endpoint = nil
        frameLimit = FrameDecoder.unprovenPeerFrameLimit
    }

    /// Starts `endpoint` last, with every handler in place: the first packet can arrive before this returns.
    init(endpoint: QuicEndpoint, handlers: Handlers, frameLimit: UInt32 = FrameDecoder.maxFrameLength) {
        self.endpoint = endpoint
        self.frameLimit = frameLimit
        peerAddress = nil
        carrier = Carrier(endpoint: endpoint)
        _onFrame = handlers.onFrame
        _onEnded = handlers.onEnded
        if let established = handlers.onEstablished {
            _onEstablished = { [weak self] in
                guard let self else { return }
                established(self)
            }
        }
        endpoint.start(QuicEndpoint.Events(
            onActivity: { [weak self] connection in self?.activity(on: connection) },
            onFlushed: { [weak self] in self?.afterFlush() },
            onClosed: { [weak self] _ in self?.closed() }
        ))
    }

    /// Caps the frame size any stream will buffer, or lifts the cap with nil. A link a listener accepted starts capped, since its peer has proved nothing yet.
    public func limitFrames(to limit: UInt32?) {
        lock.withLock {
            frameLimit = limit ?? FrameDecoder.maxFrameLength
            session?.frameLimit = frameLimit
        }
    }

    // MARK: - Sending

    /// `completion` runs once quiche has taken the frame (see ``QuicSession/send(_:completion:)``), or with an error if the link closes first.
    public func send(_ frame: Frame, completion: QuicSession.Completion? = nil) {
        let session = lock.withLock { () -> QuicSession? in
            if self.session == nil { early.append((frame, completion)) }
            return self.session
        }
        guard let session else { return }
        session.send(frame, completion: completion)
        carrier.queue.async { [carrier] in carrier.flush() }
    }

    /// A packet the peer must acknowledge, so a radio that sleeps between pings keeps hearing from this end. Nothing the other side's code ever sees.
    public func sendKeepAlive() {
        guard let session = lock.withLock({ session }) else { return }
        session.connection.sendAckEliciting()
        carrier.queue.async { [carrier] in carrier.flush() }
    }

    /// Bytes queued on streams that quiche has not taken yet.
    public var unsentBytes: Int { lock.withLock { session }?.unsentBytes ?? 0 }

    public var peerPublicKey: Data? { lock.withLock { session }?.peerPublicKey }

    /// The port of this link's own socket; nil for one sharing a listener's.
    public var localPort: UInt16? { endpoint?.localPort }

    public var isEstablished: Bool { lock.withLock { session }?.connection.isEstablished ?? false }

    // MARK: - On the carrier's queue

    /// After the carrier has sent what was queued.
    func afterFlush() {
        lock.withLock { session }?.releaseDatagramWaiters()
    }

    func activity(on connection: QuicConnection) {
        let (session, established, held) = lock.withLock { () -> (QuicSession, (@Sendable () -> Void)?, [(frame: Frame, completion: QuicSession.Completion?)]) in
            let session = self.session ?? QuicSession(connection: connection, isClient: !connection.isServer)
            session.frameLimit = frameLimit
            self.session = session
            let held = early
            early = []
            var announce: (@Sendable () -> Void)?
            if connection.isEstablished, !announcedEstablished, _onEstablished != nil {
                announcedEstablished = true
                announce = _onEstablished
            }
            return (session, announce, held)
        }
        for item in held { session.send(item.frame, completion: item.completion) }
        established?()
        readFrames(from: session)
        session.writeUnsent()
        reportPathEvents(on: session.connection)
    }

    private func readFrames(from session: QuicSession) {
        var overflowed = false
        do {
            try session.deliverFrames { frame in
                guard !handOver(frame), !overflowed else { return }
                overflowed = true
                linkLog.error("the peer sent more than is held before anything listens; closing")
                session.connection.close(reason: Self.tooMuchBeforeHello)
            }
        } catch {
            linkLog.error("a stream carried bytes that are not frames: \(String(describing: error), privacy: .public)")
            session.connection.close(reason: Self.unreadableStream)
        }
    }

    /// On the carrier's queue. Gives `frame` to whoever listens, behind everything still held, or holds it too when nobody does. False when more is then held than ``undeliveredLimit`` allows.
    @discardableResult
    func handOver(_ frame: Frame?) -> Bool {
        let (handler, due, withinLimit) = lock.withLock { () -> ((@Sendable (Frame) -> Void)?, [Frame], Bool) in
            if let frame { undelivered.append(frame) }
            guard let handler = _onFrame else {
                let bytes = undelivered.reduce(0) { $0 + $1.payload.count }
                return (nil, [], undelivered.count <= Self.undeliveredLimit.frames && bytes <= Self.undeliveredLimit.bytes)
            }
            defer { undelivered = [] }
            return (handler, undelivered, true)
        }
        for frame in due { handler?(frame) }
        return withinLimit
    }

    private func reportPathEvents(on connection: QuicConnection) {
        let events = connection.pathEvents()
        guard !events.isEmpty else { return }
        let handler = lock.withLock { _onPathEvent }
        for event in events { handler?(event) }
    }

    func closed() {
        let (handler, ended, session, held) = lock.withLock { () -> ((@Sendable (String?) -> Void)?, (@Sendable (QuicConnection.Ending) -> Void)?, QuicSession?, [(frame: Frame, completion: QuicSession.Completion?)])? in
            guard !reportedClosed else { return nil }
            reportedClosed = true
            let handler = _onClose
            let ended = _onEnded
            let held = early
            early = []
            closeUnheard = handler == nil
            undelivered = []
            _onClose = nil
            _onEnded = nil
            _onFrame = nil
            _onEstablished = nil
            return (handler, ended, self.session, held)
        } ?? (nil, nil, nil, [])
        let error = QuicFrameLink.Closed()
        session?.failWaiting(error)
        for item in held { item.completion?(error) }
        carrier.cancel()
        let ending = session?.connection.ending
        if let ending { linkLog.notice("the connection closed: \(ending.description, privacy: .public)") }
        handler?(ending?.description)
        ended?(ending ?? .unrecorded)
    }
}
