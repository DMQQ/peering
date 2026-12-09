import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.QuicMigrationTests {
    @Test("a frame the Mac sent into a route that had died reaches the phone once it moves to a direct path")
    func aFrameLostInTheSwitchArrivesAfterTheMove() async throws {
        try await withTestEnds { client, mac in
            let relay = try TokenRelay()
            defer { relay.stop() }
            let relayAddress = QuicAddress(host: "127.0.0.1", port: relay.port)!
            let macLink = try QuicFrameLink.listen(port: 0, relay: .init(address: relayAddress, token: TokenRelay.token(1)), configuration: QuicConfiguration(identity: mac), label: "test.mac")
            defer { macLink.close() }
            macLink.onFrame = { [weak macLink] frame in macLink?.send(frame) }
            let phone = try QuicFrameLink.dial(relayAddress, relay: .init(address: relayAddress, token: TokenRelay.token(0)), configuration: QuicConfiguration(identity: client), label: "test.phone")
            defer { phone.close() }
            let received = Received()
            phone.onFrame = { received.add($0) }
            let phoneEvents = PathEvents()
            phone.onPathEvent = { phoneEvents.add($0) }

            let hello = Frame(kind: .command, payload: Data("via relay".utf8))
            phone.send(hello)
            #expect(await received.wait { $0.contains(hello) })
            let macPort = try #require(macLink.localPort)
            let direct = try #require(QuicAddress(host: "127.0.0.1", port: macPort))
            phone.onPath { context in
                guard let context else { return }
                context.connection.probePath(local: context.local, peer: direct)
            }
            #expect(await phoneEvents.wait { $0.contains { if case .validated(_, direct) = $0 { true } else { false } } })

            relay.dropping = true
            let lost = Frame(kind: .pong, payload: Data("sent into the dead route".utf8))
            macLink.send(lost)
            try await Task.sleep(for: .milliseconds(50))
            phone.onPath { context in
                guard let context else { return }
                context.connection.migrate(local: context.local, peer: direct)
            }
            #expect(await received.wait(seconds: 1) { $0.contains(lost) })
        }
    }
}
