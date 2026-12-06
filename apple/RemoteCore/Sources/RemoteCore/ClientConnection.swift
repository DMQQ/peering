import Foundation
import Network
import Security
import os

let transportLog = Logger(subsystem: "pl.dmq.peering", category: "client")

/// One framed TLS connection to a host, in either role.
///
/// Not an actor: the app target defaults to `MainActor` isolation, and a video frame arriving on
/// the main thread is a stutter in the UI drawing it.
///
/// `@unchecked Sendable`: mutable state is guarded by `lock`.
public final class ClientConnection: @unchecked Sendable {
    private let queue: DispatchQueue
    let lock = NSLock()

    private var _connection: NWConnection?

    /// Read on whichever thread asks (a foreground check, a send) while the network queue clears it in `finish`, so every access takes the lock: an unguarded class reference torn between the two is a use after free.
    var connection: NWConnection? {
        get { lock.withLock { _connection } }
        set { lock.withLock { _connection = newValue } }
    }
    var decoder = FrameDecoder()
    private var _quic: QuicFrameLink?
    /// Set when this connection runs over QUIC instead of TLS over TCP; see ``ClientConnection+Quic``.
    var quic: QuicFrameLink? {
        get { lock.withLock { _quic } }
        set { lock.withLock { _quic = newValue } }
    }
    var readyContinuation: CheckedContinuation<Void, any Error>?
    var closedReason: Failure?
    var timeoutTask: Task<Void, Never>?
    private var observed: TLSConfig.ObservedKey?
    var _observedServerKey: Data?
    var _tlsVersion = "None"
    private var _errorDetail: TransportErrorDetail?

    var _onFrame: (@Sendable (Frame) -> Void)?
    private var _onClose: (@Sendable (Failure) -> Void)?

    /// Every whole frame the host sends. Invoked on the connection's own queue, never on the
    /// main actor, so a handler must hop deliberately before touching UI state.
    public var onFrame: (@Sendable (Frame) -> Void)? {
        get { lock.withLock { _onFrame } }
        set { lock.withLock { _onFrame = newValue } }
    }

    /// Offered every frame before it is written. Returns true when something else took it (the streams), with the completion, if any, now theirs to run.
    public var router: (@Sendable (Frame, (@Sendable (Error?) -> Void)?) -> Bool)? {
        get { lock.withLock { _router } }
        set { lock.withLock { _router = newValue } }
    }
    private var _router: (@Sendable (Frame, (@Sendable (Error?) -> Void)?) -> Bool)?

    public var onClose: (@Sendable (Failure) -> Void)? {
        get { lock.withLock { _onClose } }
        set { lock.withLock { _onClose = newValue } }
    }

    public var observedServerKey: Data? { lock.withLock { _observedServerKey } }

    public var negotiatedTLSVersion: String { lock.withLock { _tlsVersion } }

    /// The Network.framework error that ended this connection, if one did. Kept apart from ``Failure`` so that case stays a message.
    public var errorDetail: TransportErrorDetail? { lock.withLock { _errorDetail } }

    func noteErrorDetail(_ error: Error) {
        guard let detail = TransportErrorDetail(error) else { return }
        lock.withLock { _errorDetail = detail }
    }

    /// A Bonjour endpoint carries the interface the host was discovered on, which resolving it would lose.
    public var currentEndpoint: NWEndpoint? { connection?.endpoint }

    public init(label: String) {
        queue = DispatchQueue(label: label)
    }

    // MARK: - Connect

    public func connect(
        to endpoint: NWEndpoint,
        identity: SelfSignedIdentity,
        pinnedServerKey: Data?,
        timeout: TimeInterval
    ) async throws {
        let observed = TLSConfig.ObservedKey()
        self.observed = observed

        let tls = TLSConfig.clientOptions(
            identity: identity,
            pinnedServerKey: pinnedServerKey,
            observed: observed,
            queue: queue
        )
        let tcp = NWProtocolTCP.Options()
        // Nagle holds small packets up to 40 ms, latency on every mouse move and keystroke.
        tcp.noDelay = true
        let parameters = NWParameters(tls: tls, tcp: tcp)
        try await start(NWConnection(to: endpoint, using: parameters), timeout: timeout)
    }

    public func connect(
        host: String,
        port: UInt16,
        identity: SelfSignedIdentity,
        pinnedServerKey: Data?,
        timeout: TimeInterval
    ) async throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw Failure.invalidPort(port)
        }
        let observed = TLSConfig.ObservedKey()
        self.observed = observed

        let tls = TLSConfig.clientOptions(
            identity: identity,
            pinnedServerKey: pinnedServerKey,
            observed: observed,
            queue: queue
        )
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let parameters = NWParameters(tls: tls, tcp: tcp)
        try await start(
            NWConnection(to: .hostPort(host: NWEndpoint.Host(host), port: nwPort), using: parameters),
            timeout: timeout
        )
    }

    private func start(_ connection: NWConnection, timeout: TimeInterval) async throws {
        self.connection = connection

        // Armed before the connection starts: a host on the same machine reaches `.ready` while
        // `connection.start` is still on the stack, so a later timer would fire into a healthy session.
        let handle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            self?.finishIfOpen(Failure.timedOut(timeout))
        }
        lock.withLock { timeoutTask = handle }

        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                lock.withLock { readyContinuation = continuation }

                connection.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.cancelTimeout()
                        // The verify block has run by now; reading the key earlier races the handshake.
                        self.lock.withLock {
                            self._observedServerKey = self.observed?.value
                            self._tlsVersion = Self.tlsVersion(of: connection)
                        }
                        self.resumeReady(.success(()))
                        self.receiveNext()
                    case .failed(let error):
                        transportLog.error("connection failed: \(String(describing: error), privacy: .public)")
                        let failure = Failure.transport(from: error)
                        self.noteErrorDetail(error)
                        self.cancelTimeout()
                        self.resumeReady(.failure(failure))
                        self.finish(failure)
                    case .cancelled:
                        self.cancelTimeout()
                        self.resumeReady(.failure(Failure.cancelled))
                        self.finish(Failure.cancelled)
                    case .waiting(let error):
                        // A refused connection arrives as `.waiting`; left alone Network.framework
                        // retries forever, a hang for a user who just tapped a Mac.
                        transportLog.error("connection waiting: \(String(describing: error), privacy: .public)")
                        let failure = Failure.transport(from: error)
                        self.noteErrorDetail(error)
                        self.cancelTimeout()
                        self.resumeReady(.failure(failure))
                        self.finish(failure)
                        // `finish` drops the reference, so without this the waiting connection is never cancelled and outlives its session.
                        connection.cancel()
                    default:
                        break
                    }
                }
                connection.start(queue: queue)
            }
        } catch {
            cancelTimeout()
            throw error
        }
    }

    public func cancel() {
        cancelTimeout()
        connection?.cancel()
        if let quic {
            quic.close(reason: "cancelled")
            finish(.cancelled)
        }
    }

    func cancelTimeout() {
        let handle = lock.withLock { () -> Task<Void, Never>? in
            let task = timeoutTask
            timeoutTask = nil
            return task
        }
        handle?.cancel()
    }

    // MARK: - Termination

    /// Ends the connection with `failure`, once. The first reason wins: the host's explanation
    /// arrives before its close, and "connection reset" would throw away the only useful message.
    func finish(_ failure: Failure) {
        lock.lock()
        guard closedReason == nil else { lock.unlock(); return }
        closedReason = failure
        let pending = readyContinuation
        readyContinuation = nil
        let handler = _onClose
        // Callbacks may capture their owning session, so a finished transport drops them.
        _onFrame = nil
        _onClose = nil
        _connection = nil
        let quic = _quic
        _quic = nil
        lock.unlock()
        quic?.close(reason: "finished")

        pending?.resume(throwing: failure)
        handler?(failure)
    }

    func finishIfOpen(_ failure: Failure) {
        lock.lock()
        let alreadyClosed = closedReason != nil
        lock.unlock()
        guard !alreadyClosed else { return }
        connection?.cancel()
        quic?.close(reason: "timed out")
        finish(failure)
    }

    func resumeReady(_ result: Result<Void, any Error>) {
        lock.lock()
        let continuation = readyContinuation
        readyContinuation = nil
        lock.unlock()
        continuation?.resume(with: result)
    }

    private static func tlsVersion(of connection: NWConnection) -> String {
        guard let metadata = connection.metadata(definition: NWProtocolTLS.definition)
            as? NWProtocolTLS.Metadata
        else { return "None" }

        switch sec_protocol_metadata_get_negotiated_tls_protocol_version(metadata.securityProtocolMetadata) {
        case .TLSv13: return "TLS 1.3"
        case .TLSv12: return "TLS 1.2"
        default: return "unknown"
        }
    }
}
