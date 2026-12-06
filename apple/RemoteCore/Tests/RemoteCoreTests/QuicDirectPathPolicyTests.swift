import Foundation
import Testing

@testable import RemoteCore

struct QuicDirectPathPolicyTests {
    private let relay = QuicAddress(host: "65.21.127.107", port: 3479)!
    private let peer = QuicAddress(host: "203.0.113.7", port: 50_000)!
    private let start = ContinuousClock.Instant.now

    @Test("the phone probes the address the relay named, and moves onto it once it validates")
    func theDialerProbesThenMoves() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        #expect(policy.tick(now: start, silence: nil) == [.askRelay])
        #expect(policy.peerAddressAnswered(peer) == [.report(.probing(peer: "203.0.113.7:50000"))])
        #expect(policy.tick(now: start, silence: nil) == [.knock(peer), .echo(peer)])
        #expect(policy.echoAnswered(peer, now: start) == [.probe(peer)])
        let moved = policy.handle(.validated(local: relay, peer: peer))
        #expect(moved == [.migrate(to: peer), .report(.open(peer: "203.0.113.7:50000")), .onPath(.direct)])
        #expect(policy.direct == peer)
    }

    @Test("the relay's own path validating is not a direct path")
    func theRelayPathIsNotDirect() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        #expect(policy.handle(.validated(local: relay, peer: relay)).isEmpty)
        #expect(policy.direct == nil)
    }

    @Test("a direct path that goes silent falls back to the relay")
    func silenceFallsBack() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.handle(.validated(local: relay, peer: peer))
        #expect(policy.tick(now: start, silence: .milliseconds(500)).isEmpty)
        let actions = policy.tick(now: start, silence: .seconds(3))
        #expect(actions.starts(with: [.refreshRelayBinding, .migrate(to: relay), .onPath(.relay)]))
        #expect(policy.direct == nil)
    }

    @Test("silence is judged between probe rounds, which are seconds apart once the first attempts are spent")
    func silenceIsWatchedWithoutAProbeRound() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        policy.announcedAddresses([QuicAddress(host: "192.168.1.20", port: 51_515)!])
        _ = policy.handle(.validated(local: relay, peer: peer))
        for _ in 0...DirectPathSchedule.fastAttempts { _ = policy.tick(now: start, silence: .zero) }
        #expect(policy.interval == DirectPathSchedule.slowInterval)
        let actions = policy.checkPath(now: start, silence: .seconds(3))
        #expect(actions.starts(with: [.refreshRelayBinding, .migrate(to: relay), .onPath(.relay)]))
        #expect(policy.direct == nil)
    }

    @Test("an address that failed validation is not probed again for a minute")
    func aFailedAddressRests() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        let lan = QuicAddress(host: "192.168.1.20", port: 51_515)!
        policy.announcedAddresses([lan])
        _ = policy.handle(.validated(local: relay, peer: peer))
        #expect(policy.tick(now: start, silence: .zero) == [.echo(lan)])
        #expect(policy.echoAnswered(lan, now: start) == [.probe(lan)])
        _ = policy.handle(.failedValidation(local: relay, peer: lan), now: start)
        #expect(policy.echoAnswered(lan, now: start + .seconds(5)).isEmpty)
        #expect(!policy.tick(now: start + .seconds(5), silence: .zero).contains(.echo(lan)))
        #expect(!policy.tick(now: start + .seconds(59), silence: .zero).contains(.echo(lan)))
        // It answered during the rest, so the next round validates it straight away.
        #expect(policy.tick(now: start + .seconds(61), silence: .zero).contains(.probe(lan)))
    }

    @Test("a relay path that fails while a LAN session is carried onto it is not probed every tick, and a new route is asked for")
    func aFailedCarryOverRests() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, startsOnRelay: false, now: start)
        #expect(policy.tick(now: start, silence: .zero) == [.probe(relay)])
        let actions = policy.handle(.failedValidation(local: relay, peer: relay), now: start)
        #expect(actions == [.renewRelay])
        #expect(policy.tick(now: start + .milliseconds(250), silence: .zero).isEmpty)
        #expect(policy.tick(now: start + .seconds(61), silence: .zero) == [.probe(relay)])
    }

    @Test("a new network lets a failed address be tried at once")
    func aNewNetworkClearsFailures() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        let lan = QuicAddress(host: "192.168.1.20", port: 51_515)!
        policy.announcedAddresses([lan])
        _ = policy.handle(.validated(local: relay, peer: peer))
        _ = policy.handle(.failedValidation(local: relay, peer: lan), now: start)
        _ = policy.networkChanged(now: start + .seconds(1))
        policy.announcedAddresses([lan])
        #expect(policy.tick(now: start + .seconds(2), silence: .zero).contains(.echo(lan)))
    }

    @Test("falling back tells the relay where the phone is before moving onto it")
    func fallingBackRefreshesTheRelayFirst() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.handle(.validated(local: relay, peer: peer))
        let actions = policy.tick(now: start, silence: .seconds(3))
        #expect(actions.first == .refreshRelayBinding)
    }

    @Test("a relay that is still silent after the fall back is given a new route, once")
    func aSilentRelayAfterFallBackRenews() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.handle(.validated(local: relay, peer: peer))
        _ = policy.tick(now: start, silence: .seconds(3))
        #expect(!policy.tick(now: start + .seconds(1), silence: .seconds(4)).contains(.renewRelay))
        #expect(policy.tick(now: start + .seconds(4), silence: .seconds(7)).contains(.renewRelay))
        #expect(!policy.tick(now: start + .seconds(5), silence: .seconds(8)).contains(.renewRelay))
    }

    @Test("a relay that answers after the fall back is left alone")
    func aWorkingRelayIsNotRenewed() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.handle(.validated(local: relay, peer: peer))
        _ = policy.tick(now: start, silence: .seconds(3))
        #expect(!policy.tick(now: start + .seconds(4), silence: .milliseconds(200)).contains(.renewRelay))
    }

    @Test("the move back to the relay failing to validate asks for a new route")
    func aFailedRelayValidationRenews() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.handle(.validated(local: relay, peer: peer))
        _ = policy.tick(now: start, silence: .seconds(3))
        #expect(policy.handle(.failedValidation(local: relay, peer: relay), now: start + .seconds(1)) == [.renewRelay])
        #expect(policy.handle(.failedValidation(local: relay, peer: relay), now: start + .seconds(2)).isEmpty)
    }

    @Test("the Mac does not ask for a new relay route when the move back fails; it only follows the phone")
    func theListenerNeverRenewsTheRelay() {
        var policy = QuicDirectPathPolicy(role: .listener, relay: relay, now: start)
        #expect(policy.handle(.failedValidation(local: relay, peer: relay), now: start).isEmpty)
    }

    @Test("a network change on the direct path asks for a new relay route and forgets the old address")
    func aNetworkChangeOnTheDirectPathRenewsTheRelay() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.peerAddressAnswered(peer)
        _ = policy.handle(.validated(local: relay, peer: peer))
        #expect(policy.networkChanged(now: start) == [.renewRelay, .report(.notTried)])
        #expect(policy.direct == nil)
    }

    @Test("the Mac's public address survives a network change and is knocked on at once")
    func aNetworkChangeKeepsThePeerAddress() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.peerAddressAnswered(peer)
        _ = policy.networkChanged(now: start)
        #expect(policy.lastKnownPeer == peer)
        #expect(policy.tick(now: start, silence: nil).contains(.knock(peer)))
    }

    @Test("a replacement mover tries the address its predecessor learnt before the relay answers")
    func aReplacementMoverRemembersThePeer() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        policy.remember(peer: peer)
        #expect(policy.tick(now: start, silence: nil).contains(.knock(peer)))
    }

    @Test("a network change while on the relay asks for a new route, since the relay pins the old one to the old address")
    func aNetworkChangeOnTheRelayRenewsIt() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        #expect(policy.networkChanged(now: start) == [.renewRelay, .report(.notTried)])
    }

    @Test("the Mac does not renew the relay when its network changes; it follows the phone")
    func theListenerDoesNotRenew() {
        var policy = QuicDirectPathPolicy(role: .listener, relay: relay, now: start)
        _ = policy.handle(.peerMigrated(local: relay, peer: peer))
        #expect(policy.networkChanged(now: start) == [.onPath(.relay), .report(.notTried)])
    }

    @Test("the Mac only knocks, and follows the phone onto the direct path and back")
    func theListenerFollows() {
        var policy = QuicDirectPathPolicy(role: .listener, relay: relay, now: start)
        _ = policy.peerAddressAnswered(peer)
        #expect(policy.tick(now: start, silence: nil) == [.askRelay, .knock(peer)])
        #expect(policy.handle(.peerMigrated(local: relay, peer: peer)) == [.report(.open(peer: "203.0.113.7:50000")), .onPath(.direct)])
        #expect(policy.handle(.peerMigrated(local: relay, peer: relay)) == [.onPath(.relay)])
    }

    @Test("the relay route is refreshed while the session runs direct, so there is somewhere to fall back to")
    func theRelayRouteStaysWarm() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.handle(.validated(local: relay, peer: peer))
        #expect(policy.tick(now: start + .seconds(11), silence: .zero) == [.refreshRelayBinding])
    }

    @Test("an attempt that never opens is called once its time is up")
    func theVerdictComesOnce() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        let late = start + .seconds(9)
        #expect(policy.tick(now: late, silence: nil).contains(.verdictDue))
        #expect(!policy.tick(now: late, silence: nil).contains(.verdictDue))
    }

    private let lan = QuicAddress(host: "192.168.1.20", port: 50_001)!

    @Test("on the Mac's own network the phone probes the Mac's LAN address too, and a working one is a LAN path")
    func theLANAddressIsProbed() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        policy.announcedAddresses([lan])
        _ = policy.peerAddressAnswered(peer)
        #expect(policy.tick(now: start, silence: nil) == [.askRelay, .knock(peer), .echo(lan), .echo(peer)])
        #expect(policy.echoAnswered(lan, now: start) == [.probe(lan)])
        #expect(policy.handle(.validated(local: relay, peer: lan)) == [.migrate(to: lan), .report(.open(peer: "192.168.1.20:50001")), .onPath(.lan)])
    }

    @Test("a session on a public direct path moves to the LAN when that validates, and not the other way")
    func theLANBeatsAPublicPath() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        policy.announcedAddresses([lan])
        _ = policy.handle(.validated(local: relay, peer: peer))
        #expect(policy.tick(now: start, silence: .zero) == [.echo(lan)])
        #expect(policy.echoAnswered(lan, now: start) == [.probe(lan)])
        #expect(policy.handle(.validated(local: relay, peer: lan)).first == .migrate(to: lan))
        #expect(policy.handle(.validated(local: relay, peer: peer)).isEmpty)
        #expect(policy.tick(now: start, silence: .zero).isEmpty)
    }

    @Test("an announced address that is public is not taken for the LAN")
    func onlyPrivateAddressesAreAnnouncedLAN() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        policy.announcedAddresses([peer])
        #expect(policy.tick(now: start, silence: nil) == [.askRelay])
    }

    @Test("a session carried over from the LAN probes the relay first, then moves onto it")
    func aCarriedSessionMovesOntoTheRelay() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, startsOnRelay: false, now: start)
        #expect(policy.tick(now: start, silence: nil) == [.probe(relay)])
        #expect(policy.handle(.validated(local: relay, peer: relay)) == [.migrate(to: relay), .onPath(.relay)])
        #expect(policy.tick(now: start, silence: nil) == [.askRelay])
    }

    @Test("leaving the LAN asks for a new relay route instead of trusting one that may have lapsed")
    func leavingTheLANRenewsTheRelay() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        policy.announcedAddresses([lan])
        _ = policy.handle(.validated(local: relay, peer: lan))
        #expect(policy.networkChanged(now: start) == [.renewRelay, .report(.notTried)])
    }

    @Test("the relay route is not kept alive while the session is on the LAN, so relay time is not spent there")
    func noRelayRefreshOnTheLAN() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        policy.announcedAddresses([lan])
        _ = policy.handle(.validated(local: relay, peer: lan))
        #expect(policy.tick(now: start + .seconds(11), silence: .zero).isEmpty)
    }

    @Test("an announcement is trimmed to a few private addresses, never loopback")
    func announcementsAreBounded() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        let many = (1...20).map { QuicAddress(host: "192.168.1.\($0)", port: 50_000)! }
        policy.announcedAddresses([QuicAddress(host: "127.0.0.1", port: 50_000)!] + many)
        let probes = policy.tick(now: start, silence: nil).filter { if case .echo = $0 { true } else { false } }
        #expect(probes.count == 8)
        #expect(!probes.contains(.echo(QuicAddress(host: "127.0.0.1", port: 50_000)!)))
    }

    @Test("an address that never answers is not handed to quiche while the Mac is known to answer others")
    func aSilentAddressIsNeverProbedByQuiche() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        policy.announcedAddresses([lan])
        _ = policy.peerAddressAnswered(peer)
        _ = policy.echoAnswered(peer, now: start)
        let later = policy.tick(now: start + .seconds(10), silence: nil)
        #expect(later.contains(.echo(lan)))
        #expect(!later.contains(.probe(lan)))
    }

    @Test("a Mac that has never answered is probed the old way once the grace has passed")
    func aMacWithoutTheEchoIsProbedByQuiche() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.peerAddressAnswered(peer)
        #expect(!policy.tick(now: start + .seconds(1), silence: nil).contains(.probe(peer)))
        #expect(policy.tick(now: start + .seconds(4), silence: nil).contains(.probe(peer)))
        #expect(!policy.tick(now: start + .seconds(5), silence: nil).contains(.probe(peer)))
    }

    @Test("a second answer from an address already being validated starts nothing")
    func oneProbePerAnsweringAddress() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.peerAddressAnswered(peer)
        #expect(policy.echoAnswered(peer, now: start) == [.probe(peer)])
        #expect(policy.echoAnswered(peer, now: start).isEmpty)
    }
}
