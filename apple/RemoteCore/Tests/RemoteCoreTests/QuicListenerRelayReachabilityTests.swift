import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A listener making itself reachable through the relay")
    struct QuicListenerRelayReachabilityTests {
        private static func listener(_ identity: SelfSignedIdentity) throws -> QuicListener {
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: identity), label: "test.listener")
            listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }
            return listener
        }

        @Test("it asks again when the relay has not answered, so one lost datagram does not strand the phone")
        func asksUntilAnswered() async throws {
            try await withTestEnds { _, mac in
                let relay = try LoopbackSpy()
                defer { relay.close() }
                let listener = try Self.listener(mac)
                defer { listener.cancel() }
                let token = Data(repeating: 5, count: 16)

                try listener.attachRelay(.init(address: relay.address, token: token, stream: .init(host: "127.0.0.1", port: 9)))

                #expect(relay.receive()?.bytes == token)
                #expect(relay.receive()?.bytes == token + RelayStreamFrames.ping)
                let second = try #require(relay.receive())
                #expect(second.bytes == token + RelayStreamFrames.ping)
                relay.send(RelayStreamFrames.pong, to: second.from)
                _ = relay.receive(timeoutMilliseconds: 500)
                #expect(relay.receive(timeoutMilliseconds: 500) == nil, "answered: no more asking")
            }
        }

        @Test("a Mac whose UDP does not reach the relay is reached over TCP")
        func carriesOverTCP() async throws {
            try await withTestEnds { client, mac in
                let relay = try UDPBlockedRelay()
                defer { relay.stop() }
                let listener = try Self.listener(mac)
                defer { listener.cancel() }
                let address = try #require(QuicAddress(host: "127.0.0.1", port: relay.udpPort))
                let moved = Signal()
                listener.onRelayCarriedOverTCP = { moved.raise() }

                try listener.attachRelay(.init(address: address, token: relay.macToken, stream: .init(host: "127.0.0.1", port: relay.tcpPort)))
                #expect(await loopbackEventually(seconds: 8) { relay.macTokens == [relay.macToken] })
                #expect(moved.isRaised)

                let route = QuicEndpoint.RelayRoute(address: address, token: relay.phoneToken)
                let phone = try QuicFrameLink.dial(address, relay: route, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                let received = Received()
                phone.onFrame = { received.add($0) }
                let hello = Frame(kind: .command, payload: Data("hello".utf8))
                phone.send(hello)
                #expect(await received.wait { $0.contains(hello) })
            }
        }

        @Test("a port nobody came to is reported once, and not when the phone got in on the LAN")
        func reportsAnUnusedPort() async throws {
            try await withTestEnds { client, mac in
                let listener = try Self.listener(mac)
                defer { listener.cancel() }
                let nowhere = QuicEndpoint.RelayRoute(address: .fixture("127.0.0.1:9"), token: Data(repeating: 1, count: 16))
                let unused = Signal()
                listener.onRelayUnused = { unused.raise() }

                try listener.attachRelay(nowhere)
                listener.tend(at: .now + .seconds(31))
                #expect(unused.count == 1)

                try listener.attachRelay(nowhere)
                let lan = try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort))
                let phone = try QuicFrameLink.dial(lan, relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                #expect(await loopbackEventually { phone.isEstablished })
                listener.tend(at: .now + .seconds(31))
                #expect(unused.count == 1)
            }
        }
    }
}

private final class Signal: @unchecked Sendable {
    private let lock = NSLock()
    private var _count = 0
    var count: Int { lock.withLock { _count } }
    var isRaised: Bool { count > 0 }
    func raise() { lock.withLock { _count += 1 } }
}
