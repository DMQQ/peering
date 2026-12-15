import Testing

@testable import PeeringKit

@Suite struct DialRaceRefereeTests {
    @Test func theLANWinsTheMomentItIsReadyAndDoesNotFallBackToControlVideo() {
        var referee = DialRaceReferee()
        let lan = referee.addLeg(.lan)
        referee.addLeg(.relay)
        #expect(referee.legReady(lan, at: 0.3) == .win(leg: lan))
        #expect(!referee.winnerFallsBackToControlVideo)
    }

    @Test func aLegShowingThePairingCodeWinsWithoutWaitingForReady() {
        var referee = DialRaceReferee()
        let lan = referee.addLeg(.lan)
        let relay = referee.addLeg(.relay)
        #expect(referee.legIsPairing(lan) == .win(leg: lan))
        #expect(referee.legFailed(relay, at: 0.5, dialQueued: false) == .keepWaiting)
    }

    @Test func aRelayReadyFirstWaitsOutTheGraceAndWinsIfTheLANStillHasNotAnswered() {
        var referee = DialRaceReferee()
        referee.addLeg(.lan)
        let relay = referee.addLeg(.relay)
        #expect(referee.legReady(relay, at: 1.0) == .waitOutLANGrace)
        #expect(referee.graceElapsed(at: 1.0 + DialRacePolicy.lanGrace) == .win(leg: relay))
        #expect(referee.winnerFallsBackToControlVideo)
    }

    @Test func theLANAnsweringInsideTheGraceBeatsARelayThatWasReadyFirst() {
        var referee = DialRaceReferee()
        let lan = referee.addLeg(.lan)
        let relay = referee.addLeg(.relay)
        #expect(referee.legReady(relay, at: 1.0) == .waitOutLANGrace)
        #expect(referee.legReady(lan, at: 1.3) == .win(leg: lan))
        #expect(referee.graceElapsed(at: 1.8) == .keepWaiting)
    }

    @Test func onlyOneGraceRunsAtATime() {
        var referee = DialRaceReferee()
        referee.addLeg(.lan)
        let relay = referee.addLeg(.relay)
        let other = referee.addLeg(.relay)
        #expect(referee.legReady(relay, at: 1.0) == .waitOutLANGrace)
        #expect(referee.legReady(other, at: 1.1) == .keepWaiting)
    }

    @Test func theLANFailingWhileTheRelayIsReadyHandsTheRelayTheWinAtOnce() {
        var referee = DialRaceReferee()
        let lan = referee.addLeg(.lan)
        let relay = referee.addLeg(.relay)
        _ = referee.legReady(relay, at: 1.0)
        #expect(referee.legFailed(lan, at: 1.1, dialQueued: false) == .win(leg: relay))
    }

    @Test func theLANFailingBeforeTheRelayHasStartedDialsTheRelayNow() {
        var referee = DialRaceReferee()
        let lan = referee.addLeg(.lan)
        #expect(referee.legFailed(lan, at: 0.2, dialQueued: true) == .startQueuedDial)
        #expect(referee.winner == nil)
    }

    @Test func whenEveryPathFailsTheRelaysQuotaRefusalIsWhatTheSessionHears() {
        var referee = DialRaceReferee()
        let lan = referee.addLeg(.lan)
        let relay = referee.addLeg(.relay)
        referee.legRefusedOnQuota(relay)
        #expect(referee.legFailed(relay, at: 0.5, dialQueued: false) == .keepWaiting)
        #expect(referee.legFailed(lan, at: 5, dialQueued: false) == .win(leg: relay))
        #expect(referee.losersOutOfAllowance.isEmpty)
    }

    @Test func whenEveryPathFailsWithoutAQuotaRefusalTheLastFailureIsReported() {
        var referee = DialRaceReferee()
        let lan = referee.addLeg(.lan)
        let relay = referee.addLeg(.relay)
        _ = referee.legFailed(relay, at: 0.5, dialQueued: false)
        #expect(referee.legFailed(lan, at: 5, dialQueued: false) == .win(leg: lan))
    }

    @Test func aRelayOutOfTimeLosingToTailscaleIsOnlyReportedAsSpentAllowance() {
        var referee = DialRaceReferee()
        let tailnet = referee.addLeg(.direct)
        let relay = referee.addLeg(.relay)
        referee.legRefusedOnQuota(relay)
        _ = referee.legFailed(relay, at: 0.4, dialQueued: false)
        #expect(referee.legReady(tailnet, at: 0.9) == .win(leg: tailnet))
        #expect(referee.losersOutOfAllowance == [relay])
    }

    @Test func nothingChangesOnceDecided() {
        var referee = DialRaceReferee()
        let lan = referee.addLeg(.lan)
        let relay = referee.addLeg(.relay)
        _ = referee.legReady(lan, at: 0.1)
        #expect(referee.legReady(relay, at: 0.2) == .keepWaiting)
        #expect(referee.legFailed(lan, at: 0.3, dialQueued: false) == .keepWaiting)
        #expect(referee.winner == lan)
    }
}

@Suite struct HeldUntilAdmittedTests {
    @Test func eventsBeforeAdmissionAreHeldAndDeliveredInOrderThenPassStraightThrough() {
        let queue = HeldUntilAdmitted<Int>(admitted: false)
        #expect(!queue.pass(1))
        #expect(!queue.pass(2))
        var delivered: [Int] = []
        queue.admit { delivered.append($0) }
        #expect(delivered == [1, 2])
        #expect(queue.isAdmitted)
        #expect(queue.pass(3))
    }

    @Test func anAdmittedQueueHoldsNothing() {
        let queue = HeldUntilAdmitted<Int>(admitted: true)
        #expect(queue.pass(1))
        var delivered: [Int] = []
        queue.admit { delivered.append($0) }
        #expect(delivered.isEmpty)
    }
}
