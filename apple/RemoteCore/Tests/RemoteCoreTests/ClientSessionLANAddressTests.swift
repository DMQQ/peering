import Foundation
import Network
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Dialling a Mac whose listing gives no address")
    struct ClientSessionLANAddress {
        @Test func theDialFailsWithACauseTheAppCanWord() async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, _ in
                let log = SessionLog()
                let session = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store,
                    onEvent: { log.record($0) }
                )
                defer { session.disconnect() }
                // A name no resolver accepts, so the listing resolves to nothing without a network.
                let listing = DiscoveredHost(
                    id: "lan-mac", name: "Mac", endpoint: .hostPort(host: "not an address", port: 51515),
                    protocolVersion: ProtocolInfo.version, interfaceCount: 1
                )

                await session.connect(to: .discovered(listing), timeout: 5)

                #expect(await log.awaitFailure() == ClientConnection.Failure.lanAddressNotFound.errorDescription)
                #expect(session.failureCause == .lanAddressNotFound)
                #expect(session.failureReason == .transport)
            }
        }
    }
}
