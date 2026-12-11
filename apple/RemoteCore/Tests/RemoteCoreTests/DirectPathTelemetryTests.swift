import Foundation
import Testing

@testable import RemoteCore

@Suite("Direct path telemetry")
struct DirectPathTelemetryTests {
    private func networkOrder(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) -> UInt32 {
        (UInt32(a) << 24 | UInt32(b) << 16 | UInt32(c) << 8 | UInt32(d)).bigEndian
    }

    @Test("a router that maps to a public address is reachable from anywhere")
    func publicMapping() {
        let result = PortMappingResult(errorCode: 0, externalAddress: networkOrder(203, 0, 113, 7), externalPort: UInt16(40000).bigEndian)
        #expect(result == .publicAddress)
    }

    @Test("a mapping in 100.64.0.0/10 says the ISP runs carrier-grade NAT")
    func carrierGradeMapping() {
        let result = PortMappingResult(errorCode: 0, externalAddress: networkOrder(100, 72, 1, 9), externalPort: UInt16(40000).bigEndian)
        #expect(result == .carrierGradeNAT)
    }

    @Test("a mapping in private space says a second router sits in front")
    func doubleNATMapping() {
        let result = PortMappingResult(errorCode: 0, externalAddress: networkOrder(192, 168, 1, 1), externalPort: UInt16(40000).bigEndian)
        #expect(result == .doubleNAT)
    }

    @Test("an error, a zero address or a zero port is a refusal")
    func refusals() {
        #expect(PortMappingResult(errorCode: -65563, externalAddress: networkOrder(203, 0, 113, 7), externalPort: 1) == .refused)
        #expect(PortMappingResult(errorCode: 0, externalAddress: 0, externalPort: 1) == .refused)
        #expect(PortMappingResult(errorCode: 0, externalAddress: networkOrder(203, 0, 113, 7), externalPort: 0) == .refused)
    }

    @Test("the peer's address family is named without the address")
    func peerFamily() {
        #expect(ClientSession.DirectPath.gaveUp(.noAnswer(peer: "203.0.113.7:5000")).peerFamily == "ipv4")
        #expect(ClientSession.DirectPath.open(peer: "2001:db8::1:5000").peerFamily == "ipv6")
        #expect(ClientSession.DirectPath.probing(peer: "::ffff:203.0.113.7:5000").peerFamily == "ipv4")
        #expect(ClientSession.DirectPath.gaveUp(.relayHasNoAddress).peerFamily == nil)
        #expect(ClientSession.DirectPath.notTried.peerFamily == nil)
    }
}
