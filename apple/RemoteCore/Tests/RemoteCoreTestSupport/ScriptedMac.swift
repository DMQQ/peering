import Foundation
import RemoteCore

/// A Mac the tests script frame by frame, listening over QUIC as the real one does on the LAN.
public final class ScriptedMac: @unchecked Sendable {
    private let listener: QuicListener
    /// Guards `accepted`.
    private let lock = NSLock()
    private var accepted: [MacLink] = []

    public init(identity: SelfSignedIdentity) throws {
        listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: identity), label: "test.scripted-mac")
        listener.onLink = { [weak self] quic, _ in
            guard let self else { return quic.close() }
            // Taken from here rather than when the test asks, so a frame the client sends before the test looks is still collected.
            let link = MacLink(quic)
            self.lock.withLock { self.accepted.append(link) }
        }
    }

    public var port: UInt16 { listener.localPort }

    public func start() async {}

    public func stop() { listener.cancel() }

    /// Takes connections in the order they arrive.
    public func nextConnection(within seconds: TimeInterval = 10) async -> MacLink? {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if let link = take() {
                await link.waitUntilReady()
                return link
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return nil
    }

    private func take() -> MacLink? {
        lock.lock()
        defer { lock.unlock() }
        return accepted.isEmpty ? nil : accepted.removeFirst()
    }
}
