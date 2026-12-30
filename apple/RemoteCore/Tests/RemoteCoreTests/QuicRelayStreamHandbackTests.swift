import Darwin
import Foundation
import Testing

@testable import RemoteCore

/// A relay's TCP port that takes a token and then whatever is carried, and can hang up on the phone.
private final class HangUpRelayPort: @unchecked Sendable {
    let port: UInt16
    private let listener: Int32
    private let lock = NSLock()
    private var stream: Int32 = -1
    private var _tokens: [Data] = []
    var tokens: [Data] { lock.withLock { _tokens } }

    init() throws {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard bound == 0, Darwin.listen(descriptor, 1) == 0 else { throw TestSetupError("no TCP port for the relay") }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) } }
        port = UInt16(bigEndian: address.sin_port)
        listener = descriptor
        Thread.detachNewThread { [self] in serve() }
    }

    private func serve() {
        let accepted = accept(listener, nil, nil)
        guard accepted >= 0 else { return }
        var token = [UInt8](repeating: 0, count: 16)
        guard recv(accepted, &token, token.count, MSG_WAITALL) == token.count else { return }
        lock.withLock {
            stream = accepted
            _tokens.append(Data(token))
        }
    }

    func hangUp() {
        let taken = lock.withLock { () -> Int32 in
            defer { stream = -1 }
            return stream
        }
        if taken >= 0 { close(taken) }
    }

    func stop() {
        hangUp()
        close(listener)
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A phone whose relay route moves to TCP and back")
    struct QuicRelayStreamHandbackTests {
        @Test("a relay silent over UDP takes the session onto TCP, and hanging up hands it back to UDP")
        func theCarrierTakesOverAndHandsBack() async throws {
            try await withTestEnds { client, _ in
                let silent = try LoopbackSpy()
                let tcp = try HangUpRelayPort()
                defer { silent.close(); tcp.stop() }
                let token = Data(repeating: 6, count: 16)
                let route = QuicEndpoint.RelayRoute(address: silent.address, token: token, stream: .init(host: "127.0.0.1", port: tcp.port))
                let phone = try QuicFrameLink.dial(silent.address, relay: route, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let endpoint = try #require(phone.endpoint)

                #expect(await loopbackEventually(seconds: 8) { endpoint.queue.sync { endpoint.relayStream != nil } }, "no answer to the pings: carried over TCP")
                #expect(await loopbackEventually { tcp.tokens == [token] }, "the relay is shown the token first")

                // What went out over UDP before the carrier took over must not pass for what goes out after it.
                while silent.receive(timeoutMilliseconds: 0) != nil {}
                tcp.hangUp()
                #expect(await loopbackEventually { endpoint.queue.sync { endpoint.relayStream == nil } }, "the carrier closed: back to UDP")
                #expect(endpoint.queue.sync { endpoint.relayAnswered } == false)
                // Longer than a token or a ping, so one of the connection's own packets.
                let packet = silent.receive(matching: { $0.starts(with: token) && $0.count > 1000 }, timeoutMilliseconds: 10_000)
                #expect(packet != nil, "nothing went out over UDP after the carrier closed")
            }
        }
    }
}
