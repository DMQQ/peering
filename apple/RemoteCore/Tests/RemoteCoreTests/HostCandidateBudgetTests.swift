import Darwin
import Foundation
import Testing

@testable import RemoteCore

@Suite("The Mac's announced list fits the phone's limit by value")
struct HostCandidateBudgetTests {
    private func address(_ host: String, on interface: String = "en0") -> HostCandidates.InterfaceAddress {
        HostCandidates.InterfaceAddress(interface: interface, host: host)
    }

    private var crowdedMac: [HostCandidates.InterfaceAddress] {
        (1...4).map { address("10.0.\($0).2", on: $0 == 1 ? "en0" : "bridge10\($0)") }
            + (1...5).map { address("2001:db8::\($0)") }
            + [address("100.101.102.103", on: "utun4"), address("fd7a:115c:a1e0::1234", on: "utun4")]
    }

    private let forward = "203.0.113.7:51515"

    @Test("a shipped phone keeps the router forward and a Tailscale address from a crowded Mac")
    func shippedPhoneKeepsTheBestCandidates() {
        let announced = HostCandidates.select(from: crowdedMac, port: 51_515, includeLocal: true, sendingFrom: "2001:db8::5", forward: forward)
        var phone = QuicDirectPathPolicy(role: .dialer, relay: .fixture("203.0.113.9:30190"), onTailnet: true)
        phone.announcedAddresses(announced.compactMap(DirectCandidates.parse).compactMap { QuicAddress(host: $0.host, port: $0.port) })
        let kept = Set(phone.announced.map(\.kind))
        #expect(kept.contains(.forward))
        #expect(kept.contains(.tailnet))
    }
    private func hosts(_ list: [String]) -> [String] { list.compactMap { DirectCandidates.parse($0)?.host } }

    @Test("never more than eight, the forward included, with every kind represented")
    func fitsAndKeepsEveryKind() {
        let list = HostCandidates.select(from: crowdedMac, port: 51_515, includeLocal: true, sendingFrom: "2001:db8::5", forward: forward)
        #expect(list.count == 8)
        #expect(list == ["10.0.1.2:51515", "10.0.2.2:51515", "10.0.3.2:51515", "2001:db8::5:51515", "2001:db8::1:51515", forward, "100.101.102.103:51515", "fd7a:115c:a1e0::1234:51515"])
    }

    @Test("a kind with fewer than its share hands the spare slots to private addresses, then IPv6")
    func spareSlots() {
        let noTailnet = crowdedMac.filter { $0.interface != "utun4" }
        let list = HostCandidates.select(from: noTailnet, port: 1, includeLocal: true, forward: nil)
        #expect(hosts(list) == ["10.0.1.2", "10.0.2.2", "10.0.3.2", "10.0.4.2", "2001:db8::1", "2001:db8::2", "2001:db8::3", "2001:db8::4"])
    }

    @Test("physical interfaces come before bridges, which are still offered")
    func physicalBeforeVirtual() {
        let addresses = [address("192.168.64.1", on: "bridge100"), address("172.16.0.1", on: "vmenet0"), address("192.168.1.20", on: "en0")]
        #expect(hosts(HostCandidates.select(from: addresses, port: 1, includeLocal: true)) == ["192.168.1.20", "192.168.64.1", "172.16.0.1"])
    }

    @Test("the forward is offered whenever given, even when every other kind is full")
    func forwardAlwaysPresent() {
        let list = HostCandidates.select(from: crowdedMac, port: 1, includeLocal: true, forward: forward)
        #expect(list.contains(forward))
    }

    @Test("the phone's own list is IPv6 only, four at most, the sending address first")
    func phoneList() {
        let list = HostCandidates.select(from: crowdedMac, port: 1, includeLocal: false, sendingFrom: "2001:db8::5", forward: forward)
        #expect(hosts(list) == ["2001:db8::5", "2001:db8::1", "2001:db8::2", "2001:db8::3"])
    }
}

@Suite("The Mac knocks from every IPv6 address it announces")
struct HostKnockSourcesTests {
    private func listed(_ count: Int) -> [HostCandidates.InterfaceAddress] {
        (1...count).map { HostCandidates.InterfaceAddress(interface: "en0", host: "2001:db8::\($0)") }
    }

    private func text(_ address: in6_addr) -> String {
        var address = address
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        inet_ntop(AF_INET6, &address, &buffer, socklen_t(buffer.count))
        return String(cString: buffer)
    }

    @Test("the newest temporary address, announced first, is one the Mac knocks from")
    func announcedIPv6AreKnockedFrom() {
        let addresses = listed(6)
        let announced = HostCandidates.select(from: addresses, port: 1, includeLocal: true, sendingFrom: "2001:db8::6")
        let knocked = Set(HostCandidates.knockSources(from: addresses, sendingFrom: "2001:db8::6").map(text))
        #expect(!announced.isEmpty)
        for entry in announced {
            #expect(knocked.contains(DirectCandidates.parse(entry)?.host ?? ""))
        }
    }

    @Test("the sending-address lookup runs once per interval or when the interfaces change, not every tick")
    func lookupIsThrottled() {
        var sources = OwnIPv6Sources()
        var lookups = 0
        let start = ContinuousClock.now
        let interfaces = listed(2)
        func tick(_ offset: Duration, _ current: [HostCandidates.InterfaceAddress]) {
            sources.refresh(now: start + offset, interfaces: current) { lookups += 1; return "2001:db8::2" }
        }
        tick(.zero, interfaces)
        tick(.seconds(2), interfaces)
        tick(.seconds(28), interfaces)
        #expect(lookups == 1)
        tick(.seconds(30), interfaces)
        #expect(lookups == 2)
        tick(.seconds(32), listed(3))
        #expect(lookups == 3)
        #expect(text(sources.addresses[0]) == "2001:db8::2")
    }
}
