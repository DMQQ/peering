import Foundation
import os

let transportLog = Logger(subsystem: "pl.dmq.peering", category: "client")

/// One framed QUIC connection to a Mac.
///
/// Not an actor: the app target defaults to `MainActor` isolation, and a video frame arriving on
/// the main thread is a stutter in the UI drawing it.
///
/// `@unchecked Sendable`: mutable state is guarded by `lock`.
public final class ClientConnection: @unchecked Sendable {
    let label: String
    let lock = NSLock()

    var _quic: QuicFrameLink?
    /// The link, from the dial until the connection finishes; see ``ClientConnection+Quic``.
    var quic: QuicFrameLink? {
        get { lock.withLock { _quic } }
        set { lock.withLock { _quic = newValue } }
    }
    /// Held here because the dial makes the link; given to it then and on every change.
    var frameLimit = FrameDecoder.maxFrameLength
    var readyContinuation: CheckedContinuation<Void, any Error>?
    /// The QUIC handshake finished and the Mac's key passed the pin, possibly before anything waited for it.
    var quicIsEstablished = false
    var closedReason: Failure?
    var timeoutTask: Task<Void, Never>?
    var _observedServerKey: Data?
    var _tlsVersion = "None"

    var _onFrame: (@Sendable (Frame) -> Void)?
    private var _onClose: (@Sendable (Failure) -> Void)?

    /// Every whole frame the host sends. Invoked on the connection's own queue, never on the
    /// main actor, so a handler must hop deliberately before touching UI state.
    public var onFrame: (@Sendable (Frame) -> Void)? {
        get { lock.withLock { _onFrame } }
        set { lock.withLock { _onFrame = newValue } }
    }

    /// Offered every frame before it is written, and returns true when it took it, with the completion, if any, now its to run. Nothing in the apps sets one: the tests stand in for the wire with it.
    var router: (@Sendable (Frame, (@Sendable (Error?) -> Void)?) -> Bool)? {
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

    /// `label` names the queue the link's callbacks run on.
    public init(label: String) {
        self.label = label
    }

    public func cancel() {
        cancelTimeout()
        guard let quic else { return }
        quic.close(reason: "cancelled")
        finish(.cancelled)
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
        quic?.close(reason: "timed out")
        finish(failure)
    }
}
