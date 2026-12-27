import Testing

@testable import RemoteCore

/// The moves of a phone log of 2026-12-27: tailnet, relay, tailnet, forward inside two seconds, each onto a path that had just gone silent or had answered once.
@Suite("The mover holds a session where it is until a path has earned the move")
struct QuicDirectPathHoldDownTests {
    private let relay = QuicAddress.relayFixture
    private let lan = QuicAddress.fixture("192.168.1.20:51515")
    private let tailnet = QuicAddress.fixture("100.64.0.7:51515")
    private let forward = QuicAddress.fixture("203.0.113.7:51515")
    private let start = ContinuousClock.Instant.now

    private func isProbe(_ action: QuicDirectPathPolicy.Action) -> Bool {
        if case .probe = action { true } else { false }
    }

    /// A question to `address` on every tick and its answer, a quarter second apart, from `from` for `seconds`. Returns every action the answers led to.
    private func keepAnswering(
        _ policy: inout QuicDirectPathPolicy, _ address: QuicAddress, from: ContinuousClock.Instant, seconds: Double
    ) -> [QuicDirectPathPolicy.Action] {
        var actions: [QuicDirectPathPolicy.Action] = []
        for step in 0...Int(seconds * 4) {
            let now = from + .milliseconds(250 * step)
            actions += policy.tick(now: now, silence: .zero).filter(isProbe)
            actions += policy.echoAnswered(address, roundTrip: .milliseconds(20), now: now + .milliseconds(20))
        }
        return actions
    }

    /// A session carried off the tailnet path it dialled, which is now on the relay.
    private func carried(leftSilent: Bool) -> QuicDirectPathPolicy {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, startsOnRelay: false, leftSilent: leftSilent, onTailnet: true, now: start)
        policy.announcedAddresses([tailnet, forward])
        policy.pathInUse(peer: tailnet, roundTrip: .milliseconds(84))
        #expect(policy.handle(.validated(local: relay, peer: relay), now: start) == [.migrate(to: relay), .onPath(.relay)])
        return policy
    }

    @Test("a session carried off a silent path does not go straight back to it, though quiche still holds it validated")
    func thePathASessionWasCarriedOffRests() {
        var policy = carried(leftSilent: true)
        let soon = start + .milliseconds(360)
        #expect(policy.echoAnswered(tailnet, roundTrip: .milliseconds(80), now: soon).isEmpty)
        #expect(policy.handle(.validated(local: relay, peer: tailnet), now: soon).isEmpty)
        #expect(policy.direct == nil)
        #expect(keepAnswering(&policy, tailnet, from: start + .seconds(1), seconds: 8.5).isEmpty)
        #expect(policy.blocker(for: tailnet, now: start + .milliseconds(9600)) == .resting)
        // Its rest over, and every question answered since: now it has earned the move.
        #expect(keepAnswering(&policy, tailnet, from: start + .milliseconds(9750), seconds: 0.5) == [.probe(tailnet)])
    }

    @Test("after a silence, another path's first answer does not move the session; three seconds of answers do")
    func aSilenceHoldsTheSessionOnTheRelay() {
        var policy = carried(leftSilent: true)
        #expect(policy.echoAnswered(forward, roundTrip: .milliseconds(40), now: start + .milliseconds(360)).isEmpty)
        #expect(policy.handle(.validated(local: relay, peer: forward), now: start + .milliseconds(520)).isEmpty)
        #expect(policy.direct == nil)

        #expect(keepAnswering(&policy, forward, from: start + .milliseconds(500), seconds: 2.75).isEmpty)
        #expect(keepAnswering(&policy, forward, from: start + .milliseconds(3500), seconds: 0.25) == [.probe(forward)])
        #expect(policy.handle(.validated(local: relay, peer: forward), now: start + .milliseconds(3900)).first == .migrate(to: forward))
    }

    @Test("a session carried as a precaution, its path still answering, returns to it on the first answer")
    func aPrecautionaryCarryHoldsNothing() {
        var policy = carried(leftSilent: false)
        #expect(policy.echoAnswered(tailnet, roundTrip: .milliseconds(80), now: start + .milliseconds(300)) == [.probe(tailnet)])
        #expect(policy.handle(.validated(local: relay, peer: tailnet), now: start + .milliseconds(400)).first == .migrate(to: tailnet))
    }

    @Test("a direct path that goes silent is not returned to for 10 s, and the session waits on the relay for proof from any other")
    func aDirectPathThatWentSilentRests() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        policy.announcedAddresses([lan, forward])
        #expect(policy.echoAnswered(lan, now: start) == [.probe(lan)])
        _ = policy.handle(.validated(local: relay, peer: lan), now: start)
        let silentAt = start + .seconds(20)
        #expect(policy.checkPath(now: silentAt, silence: .seconds(2)).contains(.migrate(to: relay)))

        #expect(policy.echoAnswered(lan, roundTrip: .milliseconds(3), now: silentAt + .milliseconds(300)).isEmpty)
        #expect(policy.echoAnswered(forward, roundTrip: .milliseconds(30), now: silentAt + .milliseconds(300)).isEmpty)
        #expect(policy.blocker(for: lan, now: silentAt + .seconds(9)) == .resting)
        #expect(policy.blocker(for: forward, now: silentAt + .milliseconds(300)) == .unproven)
    }

    @Test("a second better path waits ten seconds after the first move, the LAN does not")
    func upgradesAreSpaced() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, onTailnet: true, now: start)
        policy.announcedAddresses([tailnet, forward, lan])
        #expect(policy.echoAnswered(tailnet, now: start) == [.probe(tailnet)])
        _ = policy.handle(.validated(local: relay, peer: tailnet), now: start)
        #expect(policy.direct == tailnet)

        #expect(policy.echoAnswered(forward, now: start + .seconds(2)).isEmpty)
        #expect(policy.handle(.validated(local: relay, peer: forward), now: start + .seconds(2)).isEmpty)
        #expect(policy.direct == tailnet)
        #expect(policy.echoAnswered(forward, now: start + .seconds(11)) == [.probe(forward)])

        #expect(policy.echoAnswered(lan, now: start + .seconds(2)) == [.probe(lan)])
        #expect(policy.handle(.validated(local: relay, peer: lan), now: start + .seconds(2)).first == .migrate(to: lan))
    }

    @Test("an address that answers clearly slower than the path in use is asked again, not validated")
    func aSlowerPathIsNotValidated() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        policy.announcedAddresses([lan])
        policy.pathInUse(peer: relay, roundTrip: .milliseconds(100))
        #expect(policy.echoAnswered(lan, roundTrip: .milliseconds(320), now: start).isEmpty)
        let next = policy.tick(now: start + .milliseconds(250), silence: .zero)
        #expect(next.contains(.echo(lan)))
        #expect(!next.contains(.probe(lan)))
        #expect(policy.heldBack(now: start + .milliseconds(250)) == [lan: .slower])
    }

    @Test("arriving on a LAN that answers well from the relay is instant")
    func theLANIsTakenOnItsFirstGoodAnswer() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        policy.announcedAddresses([lan])
        policy.pathInUse(peer: relay, roundTrip: .milliseconds(110))
        #expect(policy.echoAnswered(lan, roundTrip: .milliseconds(4), now: start) == [.probe(lan)])
        #expect(policy.handle(.validated(local: relay, peer: lan), now: start).first == .migrate(to: lan))
    }

    @Test("a slow direct path is given its round trip's silence before the relay, a dead one is still left")
    func theFallbackSilenceGrowsWithTheRoundTrip() {
        var policy = QuicDirectPathPolicy.dialer(relay: relay, now: start)
        _ = policy.peerAddressAnswered(forward)
        _ = policy.handle(.validated(local: relay, peer: forward), now: start)
        policy.pathInUse(peer: forward, roundTrip: .milliseconds(420))
        #expect(!policy.checkPath(now: start + .seconds(20), silence: .milliseconds(2600)).contains(.migrate(to: relay)))
        #expect(policy.checkPath(now: start + .seconds(20), silence: .milliseconds(2700)).contains(.migrate(to: relay)))
    }

    @Test("what a mover learnt goes to the one that replaces it")
    func theStandingIsHandedOn() {
        let policy = carried(leftSilent: true)
        var next = QuicDirectPathPolicy.dialer(relay: relay, onTailnet: true, now: start + .seconds(2))
        next.announcedAddresses([tailnet, forward])
        next.standing = policy.standing
        #expect(next.echoAnswered(tailnet, roundTrip: .milliseconds(80), now: start + .seconds(3)).isEmpty)
        #expect(next.blocker(for: tailnet, now: start + .seconds(3)) == .resting)
    }
}
