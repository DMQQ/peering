import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A listener whose owner starts listening after it has started reading")
    struct QuicLateHandlers {
        @Test("a link that arrived before the owner listened is handed over when it does")
        func aLinkAcceptedBeforeTheOwnerListens() async throws {
            try await withTestEnds { client, mac in
                let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
                defer { listener.cancel() }
                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }
                try #require(await loopbackEventually { phone.isEstablished }, "the phone never connected")

                let links = Counter()
                listener.onLink = { _, _ in links.add() }

                #expect(await loopbackEventually { links.value == 1 }, "a phone that arrived before the owner listened was never handed over")
            }
        }

        @Test("handlers given when the listener is made hear the first phone")
        func handlersGivenAtTheStart() async throws {
            try await withTestEnds { client, mac in
                let links = Counter()
                let listener = try QuicListener(
                    port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener",
                    handlers: QuicListener.Handlers(onLink: { _, _ in links.add() })
                )
                defer { listener.cancel() }
                let phone = try QuicFrameLink.dial(try #require(QuicAddress(host: "127.0.0.1", port: listener.localPort)), relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
                defer { phone.close() }

                #expect(await loopbackEventually { phone.isEstablished }, "the phone never connected")
                #expect(links.value == 1)
                #expect(listener.onLink != nil)
            }
        }
    }
}
