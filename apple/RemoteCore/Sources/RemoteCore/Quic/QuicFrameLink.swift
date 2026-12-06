import Foundation
import os

private let linkLog = Logger(subsystem: "pl.dmq.peering", category: "quic")

/// A Peering session's whole transport over QUIC, shaped like the framed TLS connections it replaces: frames in through ``send(_:)``, frames out through ``onFrame``, the peer's key for the pin check, and one ``onClose``.
///
/// `@unchecked Sendable`: callbacks are guarded by `lock`; the carrier and session are themselves safe to call from any thread.
public final class QuicFrameLink: @unchecked Sendable {
    /// What moves this link's packets: a socket of its own (``QuicEndpoint``) or a share of a listener's (``QuicListener``).
    struct Carrier: Sendable {
        let queue: DispatchQueue
        /// Sends what the connection has queued; runs on `queue`.
        let flush: @Sendable () -> Void
        /// Stops carrying this link's packets; runs on `queue`.
        let cancel: @Sendable () -> Void
        /// The socket-side half of ``PathContext``; runs on `queue`. Nil when the carrier cannot move paths.
        var paths: (@Sendable () -> PathSockets?)?
        /// Whether packets are still waiting in the pacer; runs on `queue`.
        var hasPacedPackets: @Sendable () -> Bool = { false }
        /// Writes the pacer's packets at once; runs on `queue`.
        var writePacedNow: @Sendable () -> Void = {}
    }

    /// What a path mover needs from the socket under a link, on the carrier's queue.
    struct PathSockets {
        let local: QuicAddress
        let relay: QuicAddress?
        let silence: Duration?
        /// Nil where the carrier does not track them.
        var relaySilence: Duration?
        var elsewhereSilence: Duration?
        let knock: (QuicAddress) -> Void
        let refreshRelayBinding: () -> Void
        /// Nil-equivalents where the carrier cannot ask or hear answers.
        var sendProbe: (QuicAddress) -> Void = { _ in }
        var takeProbeReplies: () -> [QuicAddress] = { [] }
    }

    private let carrier: Carrier
    /// Owned when the link has a socket of its own, so the socket lives as long as the link.
    private let endpoint: QuicEndpoint?
    private let lock = NSLock()
    private var session: QuicSession?
    private var _onFrame: (@Sendable (Frame) -> Void)?
    private var _onClose: (@Sendable (String?) -> Void)?
    private var _onEstablished: (@Sendable () -> Void)?
    private var announcedEstablished = false
    private var reportedClosed = false
    /// Frames already split from bytes handed to ``send(bytes:completion:)``, which may cut a frame in two.
    private var outgoingDecoder = FrameDecoder()
    /// Frames sent before the first packet created the session; sent the moment it exists.
    private var early: [(frame: Frame, completion: QuicSession.Completion?)] = []

    /// Frames that arrived before anything listened, handed over the moment ``onFrame`` is set: on a LAN the phone's first frames ride the packets that finish the handshake, ahead of the Mac attaching its session.
    private var undelivered: [Frame] = []
    /// What a peer may make this end hold before anything listens: the opening frames are small, and a stranger who has not said hello yet must not fill memory.
    static let undeliveredLimit = (frames: 64, bytes: 256 * 1024)

    public var onFrame: (@Sendable (Frame) -> Void)? {
        get { lock.withLock { _onFrame } }
        set {
            let held = lock.withLock { () -> [Frame] in
                _onFrame = newValue
                guard newValue != nil else { return [] }
                defer { undelivered = [] }
                return undelivered
            }
            guard let newValue, !held.isEmpty else { return }
            carrier.queue.async { for frame in held { newValue(frame) } }
        }
    }

    /// The reason, when the peer or quiche gave one. Called once.
    public var onClose: (@Sendable (String?) -> Void)? {
        get { lock.withLock { _onClose } }
        set { lock.withLock { _onClose = newValue } }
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
    }

    private init(endpoint: QuicEndpoint) {
        self.endpoint = endpoint
        peerAddress = nil
        carrier = Carrier(
            queue: endpoint.queue,
            flush: { [weak endpoint] in endpoint?.flush() },
            cancel: { [weak endpoint] in endpoint?.cancel() },
            paths: { [weak endpoint] in
                guard let endpoint else { return nil }
                return PathSockets(
                    local: endpoint.localAddress,
                    relay: endpoint.relayAddress,
                    silence: endpoint.silence,
                    relaySilence: endpoint.relaySilence,
                    elsewhereSilence: endpoint.elsewhereSilence,
                    knock: { endpoint.knock($0) },
                    refreshRelayBinding: { endpoint.refreshRelayBinding() },
                    sendProbe: { endpoint.sendProbe(to: $0) },
                    takeProbeReplies: { endpoint.takeProbeReplies() }
                )
            },
            hasPacedPackets: { [weak endpoint] in endpoint?.hasPacedPackets ?? false },
            writePacedNow: { [weak endpoint] in endpoint?.writePacedNow() }
        )
        endpoint.onActivity = { [weak self] connection in self?.activity(on: connection) }
        endpoint.onFlushed = { [weak self] in self?.afterFlush() }
        endpoint.onClosed = { [weak self] _ in self?.closed() }
    }

    /// The phone's end: dials `peer`, which is the relay when `relay` is given.
    public static func dial(_ peer: QuicAddress, relay: QuicEndpoint.RelayRoute?, configuration: QuicConfiguration, label: String) throws -> QuicFrameLink {
        let endpoint = try QuicEndpoint.connect(to: peer, configuration: configuration, queue: DispatchQueue(label: label), relay: relay)
        return QuicFrameLink(endpoint: endpoint)
    }

    /// The Mac's end: waits for the phone behind the relay, or on `port` when `relay` is nil.
    public static func listen(port: UInt16, relay: QuicEndpoint.RelayRoute?, configuration: QuicConfiguration, label: String) throws -> QuicFrameLink {
        let endpoint = try QuicEndpoint.listen(port: port, configuration: configuration, queue: DispatchQueue(label: label), relay: relay)
        return QuicFrameLink(endpoint: endpoint)
    }

    // MARK: - Sending

    /// `completion` runs once quiche has taken the frame (see ``QuicSession/send(_:completion:)``), or with an error if the link closes first.
    public func send(_ frame: Frame, completion: QuicSession.Completion? = nil) {
        let session = lock.withLock { () -> QuicSession? in
            if session == nil { early.append((frame, completion)) }
            return session
        }
        guard let session else { return }
        session.send(frame, completion: completion)
        carrier.queue.async { [carrier] in carrier.flush() }
    }

    /// Bytes already framed by ``FrameEncoder``, as the picture's sender produces them: split back into frames so each goes where its kind belongs. `completion` runs once the last whole frame in them has been taken.
    public func send(bytes: Data, completion: QuicSession.Completion? = nil) {
        let frames = lock.withLock { () -> [Frame] in
            outgoingDecoder.append(bytes)
            var frames: [Frame] = []
            while let frame = try? outgoingDecoder.next() { frames.append(frame) }
            return frames
        }
        guard !frames.isEmpty else {
            completion?(nil)
            return
        }
        for (index, frame) in frames.enumerated() {
            send(frame, completion: index == frames.count - 1 ? completion : nil)
        }
    }

    /// Bytes queued on streams that quiche has not taken yet.
    public var unsentBytes: Int { lock.withLock { session }?.unsentBytes ?? 0 }

    public var peerPublicKey: Data? { lock.withLock { session }?.peerPublicKey }

    /// The port of this link's own socket; nil for one sharing a listener's.
    public var localPort: UInt16? { endpoint?.localPort }

    public var isEstablished: Bool { lock.withLock { session }?.connection.isEstablished ?? false }

    /// Lets what was sent before it leave first, up to ``closeDrainLimit``, then sends the close at once and reports it here.
    /// A fixed 0.2 s cancel lost both on a slow or capped link: quiche emits only the close once one is queued, and the pacer still held the last frames (the phone's "forget me" among them) when the cancel threw them away.
    public func close(reason: String = "closed") {
        let session = lock.withLock { session }
        carrier.queue.async { [self] in
            guard let session else { return closed() }
            drainThenClose(session, reason: reason, deadline: .now + Self.closeDrainLimit, graceUntil: nil)
        }
    }

    static let closeDrainLimit: Duration = .seconds(3)

    /// On the carrier's queue. Drained means quiche took every frame and the pacer wrote every packet; one round trip more lets a lost last packet be repaired.
    private func drainThenClose(_ session: QuicSession, reason: String, deadline: ContinuousClock.Instant, graceUntil: ContinuousClock.Instant?) {
        carrier.flush()
        let now = ContinuousClock.now
        var grace = graceUntil
        if grace == nil, session.unsentBytes == 0, !carrier.hasPacedPackets() {
            let roundTrip = session.connection.pathSample?.roundTrip ?? .milliseconds(100)
            grace = now + min(roundTrip, .milliseconds(500))
        }
        if now < deadline, grace.map({ now < $0 }) ?? true, !session.connection.isClosed {
            carrier.queue.asyncAfter(deadline: .now() + .milliseconds(20)) { [self] in
                drainThenClose(session, reason: reason, deadline: deadline, graceUntil: grace)
            }
            return
        }
        session.connection.close(reason: reason)
        carrier.flush()
        carrier.writePacedNow()
        closed()
    }

    /// What quiche measures about the path, and the datagrams it has not sent yet: what the picture's bitrate is set from.
    public var pathSample: QuicConnection.PathSample? { lock.withLock { session }?.connection.pathSample }
    public var datagramBacklogBytes: Int { lock.withLock { session }?.connection.datagramBacklogBytes ?? 0 }

    // MARK: - Paths

    /// What path work sees on the carrier's queue.
    public struct PathContext {
        public let connection: QuicConnection
        public let local: QuicAddress
        public let relay: QuicAddress?
        /// Since any packet last arrived.
        public let silence: Duration?
        /// Since a packet last arrived from the relay, and from anywhere else.
        public let relaySilence: Duration?
        public let elsewhereSilence: Duration?
        let sockets: PathSockets

        public func knock(_ address: QuicAddress) { sockets.knock(address) }
        public func echo(_ address: QuicAddress) { sockets.sendProbe(address) }
        public func takeProbeReplies() -> [QuicAddress] { sockets.takeProbeReplies() }
        public func refreshRelayBinding() { sockets.refreshRelayBinding() }
    }

    /// Runs `work` on the carrier's queue, then sends what it queued. `work` gets nil before the connection exists, or when the carrier cannot move paths.
    public func onPath(_ work: @escaping @Sendable (PathContext?) -> Void) {
        carrier.queue.async { [weak self] in
            guard let self, let connection = lock.withLock({ session })?.connection, let sockets = carrier.paths?() else { return work(nil) }
            work(PathContext(
                connection: connection, local: sockets.local, relay: sockets.relay, silence: sockets.silence,
                relaySilence: sockets.relaySilence, elsewhereSilence: sockets.elsewhereSilence, sockets: sockets
            ))
            carrier.flush()
        }
    }

    /// Sends this end's packets for `route`'s address through the relay from now on, the relay told where this end is by a bare-token bind. For a phone whose session started on the LAN and is about to move there.
    public func useRelay(_ route: QuicEndpoint.RelayRoute) {
        endpoint?.useRelay(route)
    }

    // MARK: - On the carrier's queue

    /// After the carrier has sent what was queued.
    func afterFlush() {
        lock.withLock { session }?.releaseDatagramWaiters()
    }

    func activity(on connection: QuicConnection) {
        let (session, established, held) = lock.withLock { () -> (QuicSession, (@Sendable () -> Void)?, [(frame: Frame, completion: QuicSession.Completion?)]) in
            let session = self.session ?? QuicSession(connection: connection, isClient: !connection.isServer)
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
        do {
            let frames = try session.takeFrames()
            let (handler, overflowed) = lock.withLock { () -> ((@Sendable (Frame) -> Void)?, Bool) in
                guard _onFrame == nil else { return (_onFrame, false) }
                undelivered.append(contentsOf: frames)
                let bytes = undelivered.reduce(0) { $0 + $1.payload.count }
                return (nil, undelivered.count > Self.undeliveredLimit.frames || bytes > Self.undeliveredLimit.bytes)
            }
            if overflowed {
                linkLog.error("the peer sent more than is held before anything listens; closing")
                session.connection.close(reason: "too much before the hello")
            }
            for frame in frames { handler?(frame) }
        } catch {
            linkLog.error("a stream carried bytes that are not frames: \(String(describing: error), privacy: .public)")
            session.connection.close(reason: "unreadable stream")
        }
        session.writeUnsent()
        reportPathEvents(on: session.connection)
    }

    private func reportPathEvents(on connection: QuicConnection) {
        let events = connection.pathEvents()
        guard !events.isEmpty else { return }
        // Each move retires a connection id; without fresh ones the next probe is refused.
        connection.issueSpareConnectionIDs()
        let handler = lock.withLock { _onPathEvent }
        for event in events { handler?(event) }
    }

    func closed() {
        let (handler, session, held) = lock.withLock { () -> ((@Sendable (String?) -> Void)?, QuicSession?, [(frame: Frame, completion: QuicSession.Completion?)])? in
            guard !reportedClosed else { return nil }
            reportedClosed = true
            let handler = _onClose
            let held = early
            early = []
            _onClose = nil
            _onFrame = nil
            _onEstablished = nil
            return (handler, session, held)
        } ?? (nil, nil, [])
        let error = QuicFrameLink.Closed()
        session?.failWaiting(error)
        for item in held { item.completion?(error) }
        carrier.cancel()
        let reason = session?.connection.closeReason
        if let reason { linkLog.notice("the connection closed: \(reason, privacy: .public)") }
        handler?(reason)
    }
}
