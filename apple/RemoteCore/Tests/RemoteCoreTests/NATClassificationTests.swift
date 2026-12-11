import Foundation
import Testing

@testable import RemoteCore

@Suite("STUN and NAT classification")
struct NATClassificationTests {
    private let transactionID = Data((1...12).map { UInt8($0) })

    /// A Binding success as a server sends it: header, then one attribute.
    private func answer(type: UInt16, port: UInt16, address: UInt32, id: Data? = nil) -> Data {
        var bytes: [UInt8] = [0x01, 0x01, 0x00, 0x0c, 0x21, 0x12, 0xa4, 0x42]
        bytes += [UInt8](id ?? transactionID)
        bytes += [UInt8(type >> 8), UInt8(type & 0xff), 0x00, 0x08, 0x00, 0x01]
        bytes += [UInt8(port >> 8), UInt8(port & 0xff)]
        bytes += [24, 16, 8, 0].map { UInt8((address >> UInt32($0)) & 0xff) }
        return Data(bytes)
    }

    @Test("a request is a 20-byte Binding with the magic cookie and the transaction id")
    func request() {
        let bytes = [UInt8](STUNMessage.request(transactionID: transactionID))
        #expect(bytes.count == 20)
        #expect(Array(bytes[0..<8]) == [0x00, 0x01, 0x00, 0x00, 0x21, 0x12, 0xa4, 0x42])
        #expect(Array(bytes[8...]) == [UInt8](transactionID))
    }

    @Test("XOR-MAPPED-ADDRESS is unmasked with the magic cookie")
    func xorMapped() {
        // 203.0.113.7:40000, masked as a server masks it.
        let packet = answer(type: 0x0020, port: 40000 ^ 0x2112, address: 0xCB00_7107 ^ 0x2112_A442)
        let mapped = STUNMessage.mappedAddress(in: packet, transactionID: transactionID)
        #expect(mapped?.host == "203.0.113.7")
        #expect(mapped?.port == 40000)
    }

    @Test("plain MAPPED-ADDRESS from an old server is read as it is")
    func plainMapped() {
        let mapped = STUNMessage.mappedAddress(in: answer(type: 0x0001, port: 40000, address: 0xCB00_7107), transactionID: transactionID)
        #expect(mapped?.host == "203.0.113.7")
        #expect(mapped?.port == 40000)
    }

    @Test("an answer to another request, or a short packet, is ignored")
    func strangersIgnored() {
        let other = Data((13...24).map { UInt8($0) })
        #expect(STUNMessage.mappedAddress(in: answer(type: 0x0001, port: 1, address: 1, id: other), transactionID: transactionID) == nil)
        #expect(STUNMessage.mappedAddress(in: Data([0x01, 0x01]), transactionID: transactionID) == nil)
    }

    @Test("one public port for both servers is an easy NAT; two are a hard one, with their distance")
    func classification() {
        let own: Set<String> = ["192.168.1.20"]
        #expect(NATMapping.classify(answers: [("203.0.113.7", 40000), ("203.0.113.7", 40000)], ownAddresses: own) == .easy)
        #expect(NATMapping.classify(answers: [("203.0.113.7", 40000), ("203.0.113.7", 40002)], ownAddresses: own) == .hard(portDelta: 2))
        #expect(NATMapping.classify(answers: [("192.168.1.20", 40000), nil], ownAddresses: own) == .open)
        #expect(NATMapping.classify(answers: [nil, nil], ownAddresses: own) == .unknown)
        #expect(NATMapping.classify(answers: [("203.0.113.7", 40000), nil], ownAddresses: own) == .unknown)
    }

    @Test("analytics carry the kind, and a port distance only for a hard NAT, clamped")
    func analytics() {
        #expect(NATMapping.easy.analyticsProperties["nat_mapping"] as? String == "easy")
        #expect(NATMapping.easy.analyticsProperties["nat_port_delta"] == nil)
        #expect(NATMapping.hard(portDelta: -5000).analyticsProperties["nat_port_delta"] as? Int == -1000)
    }
}

@Suite("Tailscale candidates")
struct TailscaleCandidateTests {
    @Test("Tailscale's IPv4 and IPv6 ranges are recognised, and nothing next to them")
    func ranges() {
        #expect(AddressScope.isInTailnetRange("100.101.102.103"))
        #expect(AddressScope.isInTailnetRange("fd7a:115c:a1e0::1234"))
        #expect(!AddressScope.isInTailnetRange("100.128.0.1"))
        #expect(!AddressScope.isInTailnetRange("fd7a:115c:a1e1::1"))
        #expect(!AddressScope.isInTailnetRange("192.168.1.2"))
    }

    @Test("the Mac offers its Tailscale address though it sits on a tunnel, after its other candidates")
    func theMacOffersItsTailnetAddress() {
        let offered = HostCandidates.select(from: [
            .init(interface: "utun4", host: "100.101.102.103"),
            .init(interface: "utun2", host: "2001:db8:9::1"),
            .init(interface: "en0", host: "192.168.1.20"),
        ], port: 51_515, includeLocal: true)
        #expect(offered == ["192.168.1.20:51515", "100.101.102.103:51515"])
        #expect(HostCandidates.select(from: [.init(interface: "utun4", host: "100.101.102.103")], port: 1, includeLocal: false).isEmpty)
    }

    @Test("a Tailscale path beats the relay but loses to any real direct path, and is called Tailscale")
    func ranking() {
        let tailnet = Candidate.kind(of: .fixture("100.101.102.103:51515"), publicIPv4: .forward, onTailnet: true)
        #expect(tailnet == .tailnet)
        #expect(tailnet.rank > PathKind.relay.rank)
        #expect(PathKind.punched.rank > tailnet.rank)
        #expect(PathKind.lan.rank > tailnet.rank)
        #expect(tailnet.badge == "Tailscale")
        #expect(Candidate.announced(.fixture("100.101.102.103:51515"), onTailnet: true)?.kind == .tailnet)
        #expect(ClientSession.DirectPath.open(peer: "100.101.102.103:51515").peerFamily == "tailnet")
    }

    @Test("a phone on Tailscale moves to the Mac's tailnet address and calls it Tailscale")
    func phoneMovesOntoTheTailnet() {
        let tailnet = QuicAddress.fixture("100.101.102.103:51515")
        var policy = QuicDirectPathPolicy.dialer(onTailnet: true)
        policy.announcedAddresses([tailnet])
        _ = policy.echoAnswered(tailnet, now: .now)
        #expect(policy.handle(.validated(local: .relayFixture, peer: tailnet)).last == .onPath(.tailnet))
        #expect(policy.directKind == .tailnet)
    }

    @Test("a 100.64/10 address is the LAN when this device is not on Tailscale: an ISP router's carrier-grade NAT")
    func carrierNATOnTheLAN() {
        let gateway = QuicAddress.fixture("100.72.4.20:51515")
        #expect(Candidate.kind(of: gateway, publicIPv4: .forward, onTailnet: false) == .lan)
        #expect(Candidate.kind(of: .fixture("fd7a:115c:a1e0::9:51515"), publicIPv4: .forward, onTailnet: false) == .tailnet)
        var policy = QuicDirectPathPolicy.dialer(onTailnet: false)
        policy.announcedAddresses([gateway])
        _ = policy.echoAnswered(gateway, now: .now)
        #expect(policy.handle(.validated(local: .relayFixture, peer: gateway)).last == .onPath(.lan))
    }

    @Test("the Mac offers a 100.64/10 address on its Ethernet or Wi-Fi as a LAN address, ahead of IPv6")
    func carrierNATOfferedAsLAN() {
        let offered = HostCandidates.select(from: [
            .init(interface: "en0", host: "2001:db8::5"),
            .init(interface: "en0", host: "100.72.4.20"),
        ], port: 51_515, includeLocal: true)
        #expect(offered == ["100.72.4.20:51515", "2001:db8::5:51515"])
    }

    @Test("this device is on Tailscale only with a Tailscale address on a tunnel")
    func onTailnet() {
        #expect(HostCandidates.thisDeviceOnTailnet([.init(interface: "utun3", host: "100.101.102.103")]))
        #expect(!HostCandidates.thisDeviceOnTailnet([.init(interface: "en0", host: "100.101.102.103")]))
        #expect(!HostCandidates.thisDeviceOnTailnet([.init(interface: "utun3", host: "10.8.0.2")]))
    }
}
