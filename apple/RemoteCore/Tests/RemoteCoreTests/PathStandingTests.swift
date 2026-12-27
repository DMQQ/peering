import Testing

@testable import RemoteCore

@Suite("Whether an address has earned a move onto it")
struct PathStandingTests {
    private let lan = QuicAddress.fixture("192.168.1.20:51515")
    private let forward = QuicAddress.fixture("203.0.113.7:50000")
    private let start = ContinuousClock.Instant.now

    /// A question and its answer every quarter second from `from` for `seconds`.
    private func keepAnswering(_ standing: inout PathStanding, _ address: QuicAddress, from: ContinuousClock.Instant, seconds: Double) {
        for step in 0...Int(seconds * 4) {
            let asked = from + .milliseconds(250 * step)
            standing.asked(address, now: asked)
            standing.answered(address, roundTrip: .milliseconds(20), now: asked + .milliseconds(20))
        }
    }

    @Test("with nothing gone wrong, one answer is enough, the LAN included")
    func oneAnswerEarnsTheMoveInOrdinaryTimes() {
        var standing = PathStanding()
        #expect(standing.blocker(for: lan, kind: .lan, inUse: nil, now: start) == .unanswered)
        standing.asked(lan, now: start)
        standing.answered(lan, roundTrip: .milliseconds(4), now: start + .milliseconds(4))
        #expect(standing.blocker(for: lan, kind: .lan, inUse: .milliseconds(110), now: start + .milliseconds(4)) == nil)
    }

    @Test("an address whose answers take clearly longer than the path in use is not moved onto")
    func aClearlySlowerAddressIsHeldBack() {
        var standing = PathStanding()
        standing.answered(forward, roundTrip: .milliseconds(300), now: start)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: .milliseconds(100), now: start) == .slower)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: .milliseconds(170), now: start) == nil)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start) == nil)
        #expect(!PathStanding.isClearlySlower(.milliseconds(200), than: .milliseconds(100)))
        #expect(PathStanding.isClearlySlower(.milliseconds(201), than: .milliseconds(100)))
    }

    @Test("one slow answer among quick ones does not hold an address back")
    func theTypicalAnswerDecides() {
        var standing = PathStanding()
        for (step, milliseconds) in [20, 400, 25].enumerated() {
            standing.answered(lan, roundTrip: .milliseconds(milliseconds), now: start + .milliseconds(250 * step))
        }
        #expect(standing.blocker(for: lan, kind: .lan, inUse: .milliseconds(30), now: start + .seconds(1)) == nil)
    }

    @Test("after a silence moved the session, an address is moved onto only once it has answered every question for three seconds")
    func theHoldDownAsksForAnswersThatLast() {
        var standing = PathStanding()
        standing.wentSilent(nil, now: start)
        keepAnswering(&standing, forward, from: start, seconds: 2.75)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .milliseconds(2800)) == .unproven)
        keepAnswering(&standing, forward, from: start + .seconds(3), seconds: 0.25)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .milliseconds(3300)) == nil)
    }

    @Test("the LAN is held to the same proof inside the hold-down")
    func theHoldDownCoversTheLAN() {
        var standing = PathStanding()
        standing.wentSilent(nil, now: start)
        standing.asked(lan, now: start)
        standing.answered(lan, roundTrip: .milliseconds(4), now: start + .milliseconds(4))
        #expect(standing.blocker(for: lan, kind: .lan, inUse: nil, now: start + .milliseconds(4)) == .unproven)
    }

    @Test("a question left unanswered for a second ends the run of answers")
    func aLostQuestionStartsTheProofAgain() {
        var standing = PathStanding()
        standing.wentSilent(nil, now: start)
        keepAnswering(&standing, forward, from: start, seconds: 2)
        standing.asked(forward, now: start + .milliseconds(2250))
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .milliseconds(3300)) == .unproven)
        keepAnswering(&standing, forward, from: start + .milliseconds(3500), seconds: 2.5)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .milliseconds(6100)) == .unproven)
        keepAnswering(&standing, forward, from: start + .milliseconds(6250), seconds: 0.5)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .milliseconds(6800)) == nil)
    }

    @Test("once the hold-down is over, one answer is enough again for an address that never failed")
    func theHoldDownEnds() {
        var standing = PathStanding()
        standing.wentSilent(lan, now: start)
        let later = start + .seconds(11)
        standing.asked(forward, now: later)
        standing.answered(forward, roundTrip: .milliseconds(30), now: later)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: later) == nil)
    }

    @Test("a path that went silent rests 10 s whatever it answers, then has to keep answering, and is forgiven two minutes after its rest")
    func aPathThatWentSilentRests() {
        var standing = PathStanding()
        standing.wentSilent(lan, now: start)
        keepAnswering(&standing, lan, from: start + .seconds(1), seconds: 8)
        #expect(standing.blocker(for: lan, kind: .lan, inUse: nil, now: start + .milliseconds(9500)) == .resting)

        standing.forget(lan)
        standing.asked(lan, now: start + .seconds(11))
        standing.answered(lan, roundTrip: .milliseconds(4), now: start + .seconds(11))
        #expect(standing.blocker(for: lan, kind: .lan, inUse: nil, now: start + .seconds(11)) == .unproven)
        keepAnswering(&standing, lan, from: start + .milliseconds(11_250), seconds: 3)
        #expect(standing.blocker(for: lan, kind: .lan, inUse: nil, now: start + .milliseconds(14_300)) == nil)

        standing.forget(lan)
        standing.asked(lan, now: start + .seconds(129))
        standing.answered(lan, roundTrip: .milliseconds(4), now: start + .seconds(129))
        #expect(standing.blocker(for: lan, kind: .lan, inUse: nil, now: start + .seconds(129)) == .unproven)
        standing.forget(lan)
        standing.asked(lan, now: start + .seconds(131))
        standing.answered(lan, roundTrip: .milliseconds(4), now: start + .seconds(131))
        #expect(standing.blocker(for: lan, kind: .lan, inUse: nil, now: start + .seconds(131)) == nil)
    }

    @Test("each time a path goes silent again before it is forgiven its rest doubles, up to four minutes")
    func theRestDoubles() {
        var standing = PathStanding()
        var now = start
        for seconds in [10, 20, 40, 80, 160, 240, 240] {
            standing.wentSilent(forward, now: now)
            #expect(standing.restriction(on: forward, kind: .forward, now: now + .seconds(seconds - 1)) == .resting)
            #expect(standing.restriction(on: forward, kind: .forward, now: now + .seconds(seconds + 1)) == .unproven)
            now += .seconds(seconds + 100)
        }
    }

    @Test("a path that goes silent again after it was forgiven starts from the first rest")
    func aForgivenPathStartsAgain() {
        var standing = PathStanding()
        standing.wentSilent(forward, now: start)
        standing.wentSilent(forward, now: start + .seconds(131))
        #expect(standing.restriction(on: forward, kind: .forward, now: start + .seconds(142)) == .unproven)
    }

    @Test("two moves onto better direct paths are kept ten seconds apart, except onto the LAN")
    func upgradesAreSpacedExceptOntoTheLAN() {
        var standing = PathStanding()
        standing.movedOntoDirectPath(now: start)
        standing.answered(forward, roundTrip: nil, now: start + .seconds(2))
        standing.answered(lan, roundTrip: nil, now: start + .seconds(2))
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .seconds(2)) == .settling)
        #expect(standing.blocker(for: lan, kind: .lan, inUse: nil, now: start + .seconds(2)) == nil)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .seconds(10)) == nil)
    }

    @Test("a network change forgets what was answered, not which path failed or that the session is held")
    func aNetworkChangeKeepsRestsAndTheHoldDown() {
        var standing = PathStanding()
        standing.wentSilent(lan, now: start)
        keepAnswering(&standing, forward, from: start, seconds: 4)
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .milliseconds(4100)) == nil)
        standing.networkChanged()
        #expect(standing.blocker(for: forward, kind: .forward, inUse: nil, now: start + .milliseconds(4100)) == .unproven)
        #expect(standing.restriction(on: lan, kind: .lan, now: start + .seconds(5)) == .resting)
    }
}
