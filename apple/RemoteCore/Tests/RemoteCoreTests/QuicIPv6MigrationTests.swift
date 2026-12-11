import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.QuicMigrationTests {
    @Test("a session that reached the Mac through the relay moves onto the Mac's own socket over IPv6, and frames keep flowing")
    func aRelayedSessionMovesOntoIPv6() async throws {
        try await withTestEnds { client, mac in
            let relay = try TokenRelay()
            defer { relay.stop() }
            let relayAddress = QuicAddress(host: "127.0.0.1", port: relay.port)!
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
            defer { listener.cancel() }
            listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }
            try listener.attachRelay(.init(address: relayAddress, token: TokenRelay.token(1)))

            let phone = try QuicFrameLink.dial(relayAddress, relay: .init(address: relayAddress, token: TokenRelay.token(0)), configuration: QuicConfiguration(identity: client), label: "test.phone")
            defer { phone.close() }
            let received = Received()
            phone.onFrame = { received.add($0) }
            let events = PathEvents()
            phone.onPathEvent = { events.add($0) }
            let first = Frame(kind: .command, payload: Data("via relay".utf8))
            phone.send(first)
            #expect(await received.wait { $0.contains(first) })

            // What the Mac announces for its IPv6 address: the listener's own port, no NAT in between.
            let announced = HostCandidates.select(
                from: [.init(interface: "en0", host: "::1")], port: listener.localPort, includeLocal: true
            )
            #expect(announced.isEmpty, "loopback is never offered")
            let ipv6 = try #require(QuicAddress(host: "::1", port: listener.localPort))
            #expect(QuicDirectPathPolicy.isNativeIPv6(ipv6))

            phone.onPath { context in
                guard let context else { return }
                context.connection.probePath(local: context.local, peer: ipv6)
            }
            #expect(await events.wait { $0.contains { if case .validated(_, ipv6) = $0 { true } else { false } } })
            phone.onPath { context in
                guard let context else { return }
                context.connection.migrate(local: context.local, peer: ipv6)
            }
            let relayedBefore = relay.forwarded
            let second = Frame(kind: .command, payload: Data("over IPv6".utf8))
            phone.send(second)
            #expect(await received.wait { $0.contains(second) })
            #expect(relay.forwarded - relayedBefore < 10)
        }
    }
}
