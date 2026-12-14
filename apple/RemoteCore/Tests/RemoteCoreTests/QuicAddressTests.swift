import Foundation
import Testing

@testable import RemoteCore

@Suite("The socket addresses QUIC dials and compares")
struct QuicAddressTests {
    @Test("an IPv4 address is held as IPv4-mapped IPv6, and says so when printed")
    func ipv4IsMapped() throws {
        let address = try #require(QuicAddress(host: "192.168.1.20", port: 51515))
        #expect(address.hostText == "::ffff:192.168.1.20")
        #expect(address.port == 51515)
        #expect(address.description == "[::ffff:192.168.1.20]:51515")
    }

    @Test("a native IPv6 address keeps its own form")
    func ipv6IsKept() throws {
        let address = try #require(QuicAddress(host: "2001:db8::7", port: 443))
        #expect(address.hostText == "2001:db8::7")
        #expect(address.description == "[2001:db8::7]:443")
    }

    @Test("an IPv4 address and its mapped form are the same address, with the same hash")
    func equalAcrossForms() throws {
        let plain = try #require(QuicAddress(host: "10.0.0.2", port: 40000))
        let mapped = try #require(QuicAddress(host: "::ffff:10.0.0.2", port: 40000))
        #expect(plain == mapped)
        #expect(Set([plain, mapped]).count == 1)
    }

    @Test("a different port, host or scope is a different address")
    func differencesCount() throws {
        let base = try #require(QuicAddress(host: "10.0.0.2", port: 40000))
        #expect(base != QuicAddress(host: "10.0.0.2", port: 40001))
        #expect(base != QuicAddress(host: "10.0.0.3", port: 40000))
        let bare = try #require(QuicAddress(host: "fe80::1", port: 1))
        let scoped = try #require(QuicAddress(host: "fe80::1%lo0", port: 1))
        #expect(bare != scoped, "a link-local address means something only with its interface")
        #expect(scoped.hostText.hasSuffix("%lo0"))
    }

    @Test("text that is not a numeric address is refused")
    func notNumeric() {
        for text in ["", "localhost", "1.2.3.4.5", "256.0.0.1", "2001:db8::g", "10.0.0.1:80"] {
            #expect(QuicAddress(host: text, port: 1) == nil, "\(text)")
        }
    }

    @Test("a numeric address resolves to itself, and a name to an address of the socket's family")
    func resolving() throws {
        #expect(QuicAddress.resolve(host: "203.0.113.9", port: 7) == QuicAddress(host: "203.0.113.9", port: 7))
        let named = try #require(QuicAddress.resolve(host: "localhost", port: 80))
        #expect(named.port == 80)
        #expect(["::1", "::ffff:127.0.0.1"].contains(named.hostText))
    }

    @Test("a name that cannot be resolved gives no address")
    func unresolvable() {
        #expect(QuicAddress.resolve(host: "no-such-host.invalid", port: 80) == nil)
    }
}
