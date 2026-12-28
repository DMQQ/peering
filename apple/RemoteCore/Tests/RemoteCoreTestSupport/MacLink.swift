import Foundation
import RemoteCore
import Testing

/// One connection the scripted Mac accepted: what the client sent on it, kept in order, and the Mac's half to send back.
public final class MacLink: @unchecked Sendable {
    public let quic: QuicFrameLink
    /// Guards everything below.
    private let lock = NSLock()
    private var arrived: [Frame] = []
    private var ready = false
    private var ended = false
    private var failureReason: String?
    private var readyWaiter: CheckedContinuation<Void, Never>?

    public init(_ quic: QuicFrameLink) {
        self.quic = quic
        quic.onFrame = { [weak self] frame in self?.lock.withLock { self?.arrived.append(frame) } }
        quic.onClose = { [weak self] _ in self?.end(reason: "the connection closed") }
        quic.onEstablished = { [weak self] in self?.becameReady() }
    }

    public func waitUntilReady() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if ready || ended || quic.isEstablished {
                lock.unlock()
                continuation.resume()
            } else {
                readyWaiter = continuation
                lock.unlock()
            }
        }
    }

    private func becameReady() {
        lock.lock()
        ready = true
        let waiter = readyWaiter
        readyWaiter = nil
        lock.unlock()
        waiter?.resume()
    }

    private func end(reason: String? = nil) {
        lock.lock()
        ended = true
        if let reason, failureReason == nil { failureReason = reason }
        let waiter = readyWaiter
        readyWaiter = nil
        lock.unlock()
        waiter?.resume()
    }

    // MARK: - Sending

    public func send(_ frame: Frame) {
        quic.send(frame)
    }

    public func send<T: Encodable>(_ kind: MessageKind, _ value: T) {
        guard let payload = try? MessageCodec.encode(value) else { return }
        send(Frame(kind: kind, payload: payload))
    }

    /// Closes from this end, which the client reads as the Mac ending the session rather than its own cancel. The reason is written first because `end` keeps the first one.
    public func hangUp() {
        lock.withLock { if failureReason == nil { failureReason = "this Mac hung up" } }
        quic.close(reason: "hung up")
    }

    public func sendHello(serverID: String, alreadyPaired: Bool) {
        send(.serverHello, ServerHello(
            serverID: serverID,
            hostName: "Scripted Mac",
            protocolVersion: ProtocolInfo.version,
            alreadyPaired: alreadyPaired
        ))
    }

    // MARK: - Receiving

    public func next(within seconds: TimeInterval = 10) async -> Frame? {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if let frame = dequeue() { return frame }
            if hasEnded() { return nil }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return dequeue()
    }

    /// Checked rather than skipped: what a handshake *is* is the order of these frames, and a
    /// helper that discarded anything unexpected would pass against a client that sent them in the
    /// wrong order. It throws rather than recording, so a test stops at the first frame that was
    public func expect(_ kind: MessageKind, within seconds: TimeInterval = 10) async throws -> Frame {
        guard let frame = await next(within: seconds) else {
            let why = lock.withLock { failureReason } ?? "the connection is still open"
            throw TestSetupError("the client sent nothing where \(kind) was expected (\(why))")
        }
        guard frame.kind == kind else {
            throw TestSetupError("expected \(kind) from the client, got \(frame.kind)")
        }
        return frame
    }

    private func dequeue() -> Frame? {
        lock.lock()
        defer { lock.unlock() }
        return arrived.isEmpty ? nil : arrived.removeFirst()
    }

    private func hasEnded() -> Bool { lock.withLock { ended } }
}

@discardableResult
public func greet(_ link: MacLink, serverID: String, alreadyPaired: Bool) async throws -> ClientHello {
    let role = try await link.expect(.connectionRole)
    #expect(
        role.payload == Data([ConnectionRole.control.rawValue]),
        "the first frame has to say which channel this connection is"
    )
    let frame = try await link.expect(.clientHello)
    let hello = try MessageCodec.decode(ClientHello.self, from: frame.payload)
    #expect(hello.protocolVersion == ProtocolInfo.version)
    link.sendHello(serverID: serverID, alreadyPaired: alreadyPaired)
    return hello
}
