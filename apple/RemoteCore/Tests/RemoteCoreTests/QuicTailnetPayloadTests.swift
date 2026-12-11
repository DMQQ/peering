import Foundation
import Testing

@testable import RemoteCore

@Suite("A phone dialling a Tailscale address keeps the Mac's packets inside the tunnel")
struct QuicTailnetPayloadLimitTests {
    @Test("a Tailscale address, by either family, gets the tunnel's limit")
    func tailnetHostsGetTheTunnelLimit() {
        #expect(QuicConfiguration.udpPayloadLimit(peerHost: "100.96.94.121", thisDeviceOnTailnet: true) == QuicConfiguration.tailnetUDPPayload)
        #expect(QuicConfiguration.udpPayloadLimit(peerHost: "fd7a:115c:a1e0::a446:5e7a", thisDeviceOnTailnet: false) == QuicConfiguration.tailnetUDPPayload)
    }

    @Test("a LAN address, or carrier-grade NAT space on a phone with no Tailscale, keeps the standard size")
    func otherHostsKeepTheStandardSize() {
        #expect(QuicConfiguration.udpPayloadLimit(peerHost: "192.168.1.20", thisDeviceOnTailnet: true) == QuicConfiguration.standardUDPPayload)
        #expect(QuicConfiguration.udpPayloadLimit(peerHost: "100.96.94.121", thisDeviceOnTailnet: false) == QuicConfiguration.standardUDPPayload)
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A Mac at the standard packet size answering a phone that asked for Tailscale's")
    struct QuicTailnetPacketSizeTests {
        @Test("every packet the Mac sends fits the tunnel, and a large picture still arrives whole")
        func theMacsPacketsFitTheTunnel() async throws {
            try await withTestEnds { client, mac in
                let network = try SimulatedNetwork(
                    phone: QuicConfiguration(identity: client, udpPayload: QuicConfiguration.tailnetUDPPayload),
                    mac: QuicConfiguration(identity: mac)
                )
                try network.establish()
                let picture = Frame(kind: .videoFrame, payload: Data((0..<60_000).map { UInt8(truncatingIfNeeded: $0 &* 13) }))
                network.mac?.send(picture)
                try network.run(until: { !network.arrived.phone.isEmpty })
                #expect(network.arrived.phone == [picture])
                #expect(network.largestMacPacket <= QuicConfiguration.tailnetUDPPayload)
                #expect(network.largestMacPacket > 1_000, "the picture went as packets too small to tell anything")
            }
        }
    }
}
