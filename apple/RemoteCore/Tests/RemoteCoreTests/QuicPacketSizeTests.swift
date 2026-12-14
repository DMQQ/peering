import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Every packet is the size any QUIC path carries")
    struct QuicPacketSizeTests {
        @Test("a large picture from the Mac arrives whole in packets no bigger than the QUIC minimum")
        func theMacsPacketsFitTheSmallestPath() async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(phone: QuicConfiguration(identity: client), mac: QuicConfiguration(identity: mac))
                try network.establish()
                let picture = Frame(kind: .videoFrame, payload: Data((0..<60_000).map { UInt8(truncatingIfNeeded: $0 &* 13) }))
                network.mac?.send(picture)
                try network.run(until: { !network.arrived.phone.isEmpty })
                #expect(network.arrived.phone == [picture])
                #expect(network.largestMacPacket <= QuicConfiguration.udpPayload)
                #expect(network.largestMacPacket > 1_000, "the picture went as packets too small to tell anything")
            }
        }
    }
}
