import Foundation
import PeeringKit
import Network
import RemoteCore
import Security
import os

private let slowFrameLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// One framed connection to a peer: TLS over TCP, or a whole session over QUIC.
final class PeerConnection: @unchecked Sendable {
    let connection: NWConnection?
    /// Set instead of `connection` for a session that arrived over QUIC.
    let quic: QuicFrameLink?

    var onFrame: (@Sendable (Frame) -> Void)?
    var onClose: (@Sendable (Error?) -> Void)?
    /// Fires when the bytes handed to this connection and not yet sent pass 4 MB, and again when they fall below 1 MB.
    var onBackPressure: (@Sendable (OutboundBackPressure.Change) -> Void)?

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

    func start() {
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

    private func notify(_ change: OutboundBackPressure.Change?) {
        guard let change else { return }
        onBackPressure?(change)
    }

    func cancel() {
        connection?.cancel()
        quic?.close(reason: "cancelled")
    }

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

    private func appendAndDrain(_ data: Data) throws -> [Frame] {
        lock.lock()
        defer { lock.unlock() }
        decoder.append(data)
        var frames: [Frame] = []
        while let frame = try decoder.next() { frames.append(frame) }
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

    var peerPublicKey: Data? {
        if let quic { return quic.peerPublicKey }
        guard let metadata = connection?.metadata(definition: NWProtocolTLS.definition)
                as? NWProtocolTLS.Metadata
        else { return nil }

        let collector = CertificateCollector()
        sec_protocol_metadata_access_peer_certificate_chain(metadata.securityProtocolMetadata) { certificate in
            collector.append(sec_certificate_copy_ref(certificate).takeRetainedValue())
        }
        return collector.leaf.flatMap { SPKI.bytes(of: $0) }
    }

    /// For the diagnostics panel: anything but "TLS 1.3" means version pinning did not take effect.
    var negotiatedTLSVersion: String {
        if quic != nil { return "QUIC (TLS 1.3)" }
        guard let metadata = connection?.metadata(definition: NWProtocolTLS.definition)
                as? NWProtocolTLS.Metadata
        else { return "None" }

        let version = sec_protocol_metadata_get_negotiated_tls_protocol_version(
            metadata.securityProtocolMetadata
        )
        switch version {
        case .TLSv13: return "TLS 1.3"
        case .TLSv12: return "TLS 1.2"
        default: return "unknown"
        }
    }
}

/// Accumulates certificates from `sec_protocol_metadata_access_peer_certificate_chain`.
private final class CertificateCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var certificates: [SecCertificate] = []

    func append(_ certificate: SecCertificate) {
        lock.withLock { certificates.append(certificate) }
    }

    var leaf: SecCertificate? {
        lock.withLock { certificates.first }
    }
}
