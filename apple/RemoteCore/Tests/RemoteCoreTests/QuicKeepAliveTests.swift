import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A keepalive on an idle connection")
    struct QuicKeepAliveTests {
        @Test("it makes an idle end queue a packet, and no frame reaches either end's code")
        func aKeepAliveIsAnsweredAndDeliversNothing() async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()
                try network.run(until: { network.phone.connection.outgoing().isEmpty }, within: 5)
                let phoneFramesBefore = network.arrived.phone.count
                let macFramesBefore = network.arrived.mac.count

                network.phone.connection.sendAckEliciting()
                #expect(!network.phone.connection.outgoing().isEmpty)

                try network.run(until: { false }, within: 1)
                #expect(network.arrived.phone.count == phoneFramesBefore)
                #expect(network.arrived.mac.count == macFramesBefore)
            }
        }
    }
}
