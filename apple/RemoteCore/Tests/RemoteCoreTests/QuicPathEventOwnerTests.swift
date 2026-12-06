import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Path-event handlers handed from one direct-path mover to the next")
    struct QuicPathEventOwnerTests {
        @Test("a replaced mover clearing late leaves its successor's handler in place")
        func lateClearKeepsTheSuccessor() async throws {
            try await withTestEnds { _, mac in
                let relay = try TokenRelay()
                defer { relay.stop() }
                let relayAddress = QuicAddress(host: "127.0.0.1", port: relay.port)!
                let link = try QuicFrameLink.listen(port: 0, relay: .init(address: relayAddress, token: TokenRelay.token(1)), configuration: QuicConfiguration(identity: mac), label: "test.mac")
                defer { link.close() }

                let replaced = link.installPathEvent { _ in }
                let successor = link.installPathEvent { _ in }
                link.clearPathEvent(installedAs: replaced)
                #expect(link.onPathEvent != nil)
                link.clearPathEvent(installedAs: successor)
                #expect(link.onPathEvent == nil)
            }
        }
    }
}
