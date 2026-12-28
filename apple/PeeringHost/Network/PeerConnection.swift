import Foundation
import PeeringKit
import Network
import RemoteCore
import os

private let slowFrameLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// One framed connection to a peer: TLS over TCP, or a whole session over QUIC.
final class PeerConnection: @unchecked Sendable {
    let connection: NWConnection?
    /// Set instead of `connection` for a session that arrived over QUIC.
    let quic: QuicFrameLink?

    /// Given to ``start(onFrame:onClose:onBackPressure:)`` before anything can arrive or be sent, and never changed after: read without a lock from `queue` and from whichever thread sends.
    private var onFrame: (@Sendable (Frame) -> Void)?
    /// Set by the start too; after it, read and replaced only on `queue`.
    var onClose: (@Sendable (Error?) -> Void)?
    /// Fires when the bytes handed to this connection and not yet sent pass 4 MB, and again when they fall below 1 MB. Unchanged after the start, like `onFrame`, and called only on `queue`.
    private var onBackPressure: (@Sendable (OutboundBackPressure.Change) -> Void)?
    /// What `onBackPressure` was last told. Only on `queue`.
    private var reportedBackedUp = false

    let queue: DispatchQueue
    /// For a relayed QUIC session: moves it onto a path straight to the phone when one opens. Runs from ``start()`` until the connection ends.
    var directPath: QuicDirectPath? {
        get { lock.withLock { _directPath } }
        set {
            let remembered = lock.withLock { () -> DirectCandidates? in
                _directPath = newValue
                return phoneCandidates
            }
            if let remembered { newValue?.announced(remembered) }
        }
    }
    private var _directPath: QuicDirectPath?
    private var directPathTask: Task<Void, Never>?  // guarded by lock
    /// The phone's last announcement, kept so a mover started later (a new relay route) knocks without waiting for the phone to repeat it.
    private var phoneCandidates: DirectCandidates?  // guarded by lock
    private let lock = NSLock()
    private var decoder = FrameDecoder()
    private var skipLog = WireSkipLog()  // guarded by lock
    private var closed = false
    private var pressure = OutboundBackPressure()  // guarded by lock

    init(connection: NWConnection, queue: DispatchQueue) {
        self.connection = connection
        quic = nil
        self.queue = queue
    }

    /// For an established QUIC link. Its frames are handed on through `queue`, where a TCP connection's arrive too.
    init(quic: QuicFrameLink, queue: DispatchQueue) {
        connection = nil
        self.quic = quic
        self.queue = queue
    }

    /// Every session's frames share the server's one queue, so a slow handler delays every pong behind it: the phone shows that as ping while the link itself is fast.
    private static func noteIfSlow(_ kind: MessageKind, arrived: DispatchTime, began: DispatchTime, ended: DispatchTime) {
        let waited = Double(began.uptimeNanoseconds - arrived.uptimeNanoseconds) / 1_000_000
        let took = Double(ended.uptimeNanoseconds - began.uptimeNanoseconds) / 1_000_000
        guard waited > 200 || took > 200 else { return }
        slowFrameLog.notice("frame kind \(kind.rawValue, privacy: .public) waited \(Int(waited), privacy: .public) ms for the session queue and took \(Int(took), privacy: .public) ms to handle")
    }

    func start(
        onFrame: @escaping @Sendable (Frame) -> Void,
        onClose: @escaping @Sendable (Error?) -> Void,
        onBackPressure: @escaping @Sendable (OutboundBackPressure.Change) -> Void
    ) {
        self.onFrame = onFrame
        self.onClose = onClose
        self.onBackPressure = onBackPressure
        if let quic {
            quic.onFrame = { [weak self] frame in
                guard let self else { return }
                let arrived = DispatchTime.now()
                queue.async {
                    let began = DispatchTime.now()
                    self.onFrame?(frame)
                    Self.noteIfSlow(frame.kind, arrived: arrived, began: began, ended: .now())
                }
            }
            quic.onClose = { [weak self] _ in
                guard let self else { return }
                queue.async { self.finish(nil) }
            }
            if let directPath { run(directPath) }
            return
        }
        guard let connection else { return }
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                receiveNext()
            case .failed(let error):
                finish(error)
            case .cancelled:
                finish(nil)
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    /// Offered every frame before it is written. True when the streams took it.
    var router: (@Sendable (Frame) -> Bool)? {
        get { lock.withLock { _router } }
        set { lock.withLock { _router = newValue } }
    }
    private var _router: (@Sendable (Frame) -> Bool)?

    func send(_ frame: Frame) {
        if let router, router(frame) { return }
        send(FrameEncoder.encode(frame))
    }

    func send(_ data: Data) {
        send(data) { _ in }
    }

    /// The completion runs when the network stack has taken the bytes, which is what the count of bytes in flight is built on.
    func send(_ data: Data, completion: @escaping @Sendable (Error?) -> Void) {
        let size = data.count
        notify(lock.withLock { pressure.queued(size) })
        if let quic {
            // Waits on quiche's congestion window, the same signal TCP's send buffer gives, so output back pressure works unchanged.
            quic.send(bytes: data) { [weak self] error in
                if let self { notify(lock.withLock { pressure.completed(size) }) }
                completion(error)
            }
            return
        }
        guard let connection else {
            notify(lock.withLock { pressure.completed(size) })
            return completion(nil)
        }
        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            if let self { notify(lock.withLock { pressure.completed(size) }) }
            completion(error)
        })
    }

    var isBackedUp: Bool { lock.withLock { pressure.isBackedUp } }

    /// A change is found on whichever thread sends or completes a send, so two delivered from there could arrive in the other order and leave the receiver paused for good. Each one asks `queue` to report the level as it stands by then.
    private func notify(_ change: OutboundBackPressure.Change?) {
        guard change != nil else { return }
        queue.async { [weak self] in
            guard let self else { return }
            let backedUp = isBackedUp
            guard backedUp != reportedBackedUp else { return }
            reportedBackedUp = backedUp
            onBackPressure?(backedUp ? .backedUp : .drained)
        }
    }

    func cancel() {
        connection?.cancel()
        quic?.close(reason: "cancelled")
    }

    /// The last frame of a connection, then the close. An NWConnection cancelled before it has taken the bytes drops them, so the close waits for the completion; a QUIC link's own close lets what was sent leave first. The timer is for a completion that never comes, from a peer that has stopped reading.
    func sendThenClose(_ frame: Frame) {
        send(FrameEncoder.encode(frame)) { [self] _ in cancel() }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + Self.closeWithoutCompletion) { [self] in cancel() }
    }

    private static let closeWithoutCompletion: TimeInterval = 0.3

    /// The phone's announced addresses: remembered, and given to the mover now running if there is one.
    func phoneAnnounced(_ candidates: DirectCandidates) {
        let mover = lock.withLock { () -> QuicDirectPath? in
            phoneCandidates = candidates
            return _directPath
        }
        mover?.announced(candidates)
    }

    /// Starts moving this session between paths, replacing any mover already running.
    func run(_ mover: QuicDirectPath) {
        let task = Task { await mover.run() }
        let (previous, remembered) = lock.withLock { () -> (Task<Void, Never>?, DirectCandidates?) in
            guard !closed else { return (task, nil) }
            _directPath = mover
            defer { directPathTask = task }
            return (directPathTask, phoneCandidates)
        }
        if let remembered { mover.announced(remembered) }
        previous?.cancel()
    }

    func onQueue(_ work: @escaping @Sendable () -> Void) {
        queue.async(execute: work)
    }

    /// Caps the frame size this connection will buffer, or lifts the cap with nil. A peer that has not proved who it is gets a small one.
    func limitFrames(to limit: UInt32?) {
        lock.withLock { decoder.frameLimit = limit ?? FrameDecoder.maxFrameLength }
        quic?.limitFrames(to: limit)
    }

    private func receiveNext() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 128 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self else { return }

            if let data, !data.isEmpty {
                let frames: [Frame]
                do {
                    frames = try appendAndDrain(data)
                } catch {
                    Analytics.failed(error, in: .network, context: ["operation": "decode incoming frames"])
                    // After a framing error the next frame boundary is unknown, so there is no resynchronising.
                    finish(error)
                    connection?.cancel()
                    return
                }
                for frame in frames { onFrame?(frame) }
            }

            if let error {
                finish(error)
                connection?.cancel()
                return
            }
            if isComplete {
                // Cancel explicitly on EOF, or Network.framework retains the send half and its stack.
                finish(nil)
                connection?.cancel()
                return
            }
            receiveNext()
        }
    }

    /// The whole frames now buffered, without the ones of a kind this build has no name for: a newer phone's frame costs a line, once, and not the connection.
    private func appendAndDrain(_ data: Data) throws -> [Frame] {
        let (frames, skipped) = try lock.withLock { () -> ([Frame], [WireSkip]) in
            decoder.append(data)
            var unknownKinds: [UInt8] = []
            let frames = try decoder.drainKnown(skipped: &unknownKinds)
            return (frames, skipLog.firstSightings(in: unknownKinds.map(WireSkip.frameKind)))
        }
        WireSkipLog.write(skipped)
        return frames
    }

    private func finish(_ error: Error?) {
        lock.lock()
        let alreadyClosed = closed
        closed = true
        let pathTask = directPathTask
        directPathTask = nil
        lock.unlock()
        guard !alreadyClosed else { return }
        pathTask?.cancel()
        onClose?(error)
    }
}
