import Darwin
import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A relayed session where UDP to the relay is blocked")
    struct QuicRelayStreamTests {
        private static func echoingMac(_ identity: SelfSignedIdentity, relay: TokenRelay) throws -> QuicFrameLink {
            let link = try QuicFrameLink.listen(
                port: 0,
                relay: .init(address: QuicAddress(host: "127.0.0.1", port: relay.port)!, token: TokenRelay.token(1)),
                configuration: QuicConfiguration(identity: identity),
                label: "test.mac"
            )
            link.onFrame = { [weak link] frame in link?.send(frame) }
            return link
        }

        @Test("the phone gets no answer over UDP, carries the session over the relay's TCP port, and frames go both ways")
        func carriedOverTCP() async throws {
            try await withTestEnds { client, mac in
                let relay = try TokenRelay()
                defer { relay.stop() }
                let bridge = StreamTokenBridge(relayPort: relay.port)
                defer { bridge.stop() }
                let blocked = StreamTokenBridge.silentUDPPort()
                defer { close(blocked.descriptor) }
                let macLink = try Self.echoingMac(mac, relay: relay)
                defer { macLink.close() }

                let session = RelaySession(
                    controlHost: "127.0.0.1", controlPort: bridge.port,
                    videoHost: "127.0.0.1", videoPort: blocked.port,
                    controlToken: Data(count: 16), videoToken: TokenRelay.token(0)
                )
                let connection = ClientConnection(label: "test.phone")
                let received = Received()
                connection.onFrame = { received.add($0) }
                try await connection.connectQuic(relay: session, identity: client, pinnedServerKey: nil, timeout: 8)

                let frame = Frame(kind: .command, payload: Data("over tcp".utf8))
                connection.send(frame)
                #expect(await received.wait { $0.contains(frame) })
                #expect(bridge.carried > 0)
                connection.cancel()
            }
        }

        @Test("a relay that answers over UDP keeps the session off TCP")
        func staysOnUDPWhenAnswered() async throws {
            try await withTestEnds { client, mac in
                let relay = try TokenRelay()
                defer { relay.stop() }
                let bridge = StreamTokenBridge(relayPort: relay.port)
                defer { bridge.stop() }
                let macLink = try Self.echoingMac(mac, relay: relay)
                defer { macLink.close() }

                let session = RelaySession(
                    controlHost: "127.0.0.1", controlPort: bridge.port,
                    videoHost: "127.0.0.1", videoPort: relay.port,
                    controlToken: Data(count: 16), videoToken: TokenRelay.token(0)
                )
                let connection = ClientConnection(label: "test.phone")
                try await connection.connectQuic(relay: session, identity: client, pinnedServerKey: nil, timeout: 5)
                try await Task.sleep(for: .seconds(2))
                #expect(bridge.carried == 0)
                connection.cancel()
            }
        }
    }
}
