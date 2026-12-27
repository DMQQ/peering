import Foundation
import Testing

@testable import RemoteCore

@Suite("Direct path over IPv6 host candidates")
struct QuicDirectPathIPv6Tests {
    private let relay = QuicAddress.fixture("65.21.127.107:3479")
    private let punched = QuicAddress.fixture("203.0.113.7:50000")
    private let macIPv6 = QuicAddress.fixture("2001:db8:1::10:51515")
    private let phoneIPv6 = QuicAddress.fixture("2001:db8:2::20:60000")
    private let macLAN = QuicAddress.fixture("192.168.1.20:51515")
    private let start = ContinuousClock.Instant.now

    @Test("the phone checks the Mac's announced IPv6 address and moves onto it once it validates")
    func theDialerTriesAnnouncedIPv6() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        policy.announcedAddresses([macIPv6])
        #expect(policy.tick(now: start, silence: nil).contains(.echo(macIPv6)))
        #expect(policy.echoAnswered(macIPv6, now: start) == [.probe(macIPv6)])
        let moved = policy.handle(.validated(local: relay, peer: macIPv6))
        #expect(moved == [.migrate(to: macIPv6), .report(.open(peer: "2001:db8:1::10:51515")), .onPath(.ipv6)])
    }

    @Test("the Mac knocks on the phone's IPv6 addresses so its firewall lets the phone's checks in")
    func theListenerKnocksOnPhoneIPv6() {
        var policy = QuicDirectPathPolicy.listener(relay: relay, now: start)
        policy.announcedAddresses([phoneIPv6])
        let actions = policy.tick(now: start, silence: nil)
        #expect(actions.contains(.knock(phoneIPv6)))
        #expect(!actions.contains { if case .probe = $0 { true } else { false } })
    }

    @Test("a session on a punched IPv4 mapping keeps trying IPv6, and moves to it")
    func ipv6BeatsAPunchedMapping() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        _ = policy.handle(.validated(local: relay, peer: punched))
        policy.announcedAddresses([macIPv6])
        #expect(policy.tick(now: start, silence: .zero).contains(.echo(macIPv6)))
        // Not at once: two moves onto better direct paths are kept ten seconds apart.
        let later = start + .seconds(11)
        #expect(policy.handle(.validated(local: relay, peer: macIPv6), now: later).first == .migrate(to: macIPv6))
        #expect(policy.direct == macIPv6)
    }

    @Test("the Mac's own network beats IPv6, and IPv6 does not replace it")
    func theLANBeatsIPv6() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        policy.announcedAddresses([macLAN, macIPv6])
        _ = policy.handle(.validated(local: relay, peer: macIPv6))
        #expect(policy.handle(.validated(local: relay, peer: macLAN)).first == .migrate(to: macLAN))
        #expect(policy.handle(.validated(local: relay, peer: macIPv6)).isEmpty)
        #expect(policy.direct == macLAN)
    }

    @Test("an announced link-local or loopback address is never tried")
    func announcementsAreFiltered() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        policy.announcedAddresses([
            QuicAddress.fixture("fe80::1%lo0:1"),
            QuicAddress.fixture("::1:1"),
            QuicAddress.fixture("127.0.0.1:1"),
        ])
        #expect(policy.tick(now: start, silence: nil) == [.askRelay])
    }

    @Test("one public IPv4 address, the router's forward, is tried; any more are not")
    func onlyOneRouterForward() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        let forward = QuicAddress.fixture("198.51.100.9:4433")
        policy.announcedAddresses([forward, QuicAddress.fixture("198.51.100.10:4433"), QuicAddress.fixture("203.0.113.5:80")])
        #expect(policy.tick(now: start, silence: nil) == [.echo(forward)])
    }

    @Test("a router forward ranks with punched IPv4: below IPv6 and the LAN, above Tailscale")
    func routerForwardRank() {
        let forward = QuicAddress.fixture("198.51.100.9:4433")
        #expect(Candidate.announced(forward, onTailnet: true)?.kind == .forward)
        #expect(PathKind.ipv6.rank > PathKind.forward.rank)
        #expect(PathKind.forward.rank > PathKind.tailnet.rank)
        #expect(PathKind.forward.badge == "P2P")
    }

    @Test("the Mac does not knock on a router forward: the router already lets the phone in")
    func noKnockOnAForward() {
        var policy = QuicDirectPathPolicy.listener(relay: relay, now: start)
        policy.announcedAddresses([QuicAddress.fixture("198.51.100.9:4433")])
        #expect(!policy.tick(now: start, silence: nil).contains { if case .knock = $0 { true } else { false } })
    }

    @Test("an address announced after the fast rounds are spent gets fast rounds of its own")
    func aLateCandidateHurries() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        _ = policy.peerAddressAnswered(punched)
        for _ in 0...DirectPathSchedule.fastAttempts { _ = policy.tick(now: start, silence: nil) }
        #expect(policy.interval == DirectPathSchedule.slowInterval)
        policy.announcedAddresses([macIPv6])
        #expect(policy.interval < DirectPathSchedule.slowInterval)
    }
}

@Suite("Address scope and host candidates")
struct HostCandidatesTests {
    @Test("addresses are sorted into loopback, link-local, private and global")
    func scopes() {
        #expect(AddressScope(host: "127.0.0.1") == .loopback)
        #expect(AddressScope(host: "::1") == .loopback)
        #expect(AddressScope(host: "169.254.3.4") == .linkLocal)
        #expect(AddressScope(host: "fe80::1%en0") == .linkLocal)
        #expect(AddressScope(host: "192.168.1.2") == .privateNetwork)
        #expect(AddressScope(host: "::ffff:10.0.0.2") == .privateNetwork)
        #expect(AddressScope(host: "100.72.1.9") == .privateNetwork)
        #expect(AddressScope(host: "fd12:3456::1") == .privateNetwork)
        #expect(AddressScope(host: "203.0.113.7") == .global)
        #expect(AddressScope(host: "2a01:4f9:3b:3b91::190") == .global)
        #expect(AddressScope(host: "ff02::1") == nil)
        #expect(AddressScope(host: "relay.example") == nil)
    }

    @Test("the Mac offers its private addresses first, then its global IPv6 ones, and nothing from a tunnel")
    func theMacOffersLocalThenIPv6() {
        let addresses = [
            HostCandidates.InterfaceAddress(interface: "en0", host: "2001:db8:1::10"),
            HostCandidates.InterfaceAddress(interface: "en0", host: "192.168.1.20"),
            HostCandidates.InterfaceAddress(interface: "en0", host: "fe80::1%en0"),
            HostCandidates.InterfaceAddress(interface: "utun3", host: "2001:db8:9::1"),
            HostCandidates.InterfaceAddress(interface: "en0", host: "203.0.113.7"),
        ]
        let offered = HostCandidates.select(from: addresses, port: 51_515, includeLocal: true)
        #expect(offered == ["192.168.1.20:51515", "2001:db8:1::10:51515"])
    }

    @Test("the phone offers only global IPv6, at most four, without repeats")
    func thePhoneOffersIPv6Only() {
        let addresses = (1...6).map { HostCandidates.InterfaceAddress(interface: "pdp_ip0", host: "2001:db8:2::\($0)") }
            + [HostCandidates.InterfaceAddress(interface: "pdp_ip0", host: "2001:db8:2::1"),
               HostCandidates.InterfaceAddress(interface: "en0", host: "192.168.1.30")]
        let offered = HostCandidates.select(from: addresses, port: 60_000, includeLocal: false)
        #expect(offered == ["2001:db8:2::1:60000", "2001:db8:2::2:60000", "2001:db8:2::3:60000", "2001:db8:2::4:60000"])
    }

    @Test("an offered IPv6 candidate parses back to its host and port")
    func candidatesRoundTrip() {
        let parsed = DirectCandidates.parse("2001:db8:1::10:51515")
        #expect(parsed?.host == "2001:db8:1::10")
        #expect(parsed?.port == 51515)
        #expect(QuicAddress(host: "2001:db8:1::10", port: 51515) != nil)
    }
}
