import Foundation
import Network
import Testing

@testable import RemoteCore

@Suite("Turning a discovered Mac into the address QUIC dials")
struct QuicLANAddressTests {
    @Test("an endpoint that already names an IPv4 address and port is used as it is")
    func ipv4Endpoint() async throws {
        let endpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: 51515)
        let address = try #require(await QuicLANAddress.resolve(endpoint))
        #expect(address == QuicAddress(host: "127.0.0.1", port: 51515))
    }

    @Test("an IPv6 endpoint keeps its interface, which a link-local address means nothing without")
    func ipv6EndpointKeepsItsInterface() async throws {
        let scoped = try #require(IPv6Address("fe80::1%lo0"))
        let address = try #require(await QuicLANAddress.resolve(.hostPort(host: .ipv6(scoped), port: 51515)))
        #expect(address == QuicAddress(host: "fe80::1%lo0", port: 51515))
    }

    @Test("an endpoint that names a host is resolved")
    func namedEndpoint() async throws {
        let address = try #require(await QuicLANAddress.resolve(.hostPort(host: .name("localhost", nil), port: 4000)))
        let loopback = [QuicAddress(host: "127.0.0.1", port: 4000), QuicAddress(host: "::1", port: 4000)]
        #expect(loopback.contains(address), "\(address)")
    }

    @Test("a Bonjour service nobody advertises gives no address once the timeout passes")
    func unansweredService() async {
        let service = NWEndpoint.service(name: "no-such-mac-\(UUID().uuidString)", type: "_peering-test._tcp", domain: "local", interface: nil)
        #expect(await QuicLANAddress.resolve(service, timeout: 0.3) == nil)
    }
}
