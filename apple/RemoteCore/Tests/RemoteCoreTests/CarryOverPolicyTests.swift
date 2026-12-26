import Testing

@testable import RemoteCore

@Suite("Carrying a LAN session onto the relay")
struct CarryOverPolicyTests {
    @Test("a missed ping and half the next start a carry-over, the usual second between pongs does not")
    func silenceStartsTheMove() {
        #expect(CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: 1.6, now: 100))
        #expect(!CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: 1.1, now: 100))
        #expect(!CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: nil, now: 100))
    }

    @Test("a move off the LAN shows the reconnecting card as it starts, a route renewal or a stall already shown does not raise it again")
    func moveRaisesTheStallAtOnce() {
        #expect(CarryOverPolicy.raisesStallAsMoveStarts(isReportedMove: true, alreadyStalled: false))
        #expect(!CarryOverPolicy.raisesStallAsMoveStarts(isReportedMove: false, alreadyStalled: false))
        #expect(!CarryOverPolicy.raisesStallAsMoveStarts(isReportedMove: true, alreadyStalled: true))
    }

    @Test("no carry-over for a session the relay cannot take, or while one is under way")
    func noSecondMove() {
        #expect(!CarryOverPolicy.shouldCarry(canCarry: false, moveStartedAt: nil, silentFor: 5, now: 100))
        #expect(!CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: 97, silentFor: 5, now: 100))
        #expect(CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: 90, silentFor: 5, now: 100))
    }

    @Test("an unanswered check waits for the move once, then fails")
    func silentCheckWaitsOnce() {
        #expect(CarryOverPolicy.afterSilentCheck(canCarry: true, moveStartedAt: nil, alreadyWaited: false, now: 100) == .waitForMove)
        #expect(CarryOverPolicy.afterSilentCheck(canCarry: false, moveStartedAt: 98, alreadyWaited: false, now: 100) == .waitForMove)
        #expect(CarryOverPolicy.afterSilentCheck(canCarry: true, moveStartedAt: 98, alreadyWaited: true, now: 100) == .fail)
    }

    @Test("a session nothing can move fails at the first unanswered check, as before")
    func nothingToWaitFor() {
        #expect(CarryOverPolicy.afterSilentCheck(canCarry: false, moveStartedAt: nil, alreadyWaited: false, now: 100) == .fail)
        #expect(CarryOverPolicy.afterSilentCheck(canCarry: false, moveStartedAt: 80, alreadyWaited: false, now: 100) == .fail)
    }

    @Test("a move onto the relay with no reply for 1.2 seconds is given up")
    func unansweredMoveIsGivenUp() {
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 100, lastReplyAt: 95, now: 101.3))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: nil, lastReplyAt: nil, now: 102))
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 100, lastReplyAt: 95, now: 101))
    }

    @Test("a move the Mac answered, or no move at all, is left alone")
    func answeredMoveIsKept() {
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 100, lastReplyAt: 101, now: 110))
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: nil, restartedAt: nil, lastReplyAt: nil, now: 110))
    }

    @Test("a keyframe through the relay with no pong is still a move the Mac did not follow")
    func aStrayKeyframeDoesNotHoldOffTheRedial() {
        // The 2026-12-08 handover: one queued keyframe arrived 0.9 s after the move and no pong ever did.
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 100, lastReplyAt: 95, now: 101.3))
    }

    @Test("time frozen in the background is not the Mac's silence: the wait runs from the resume")
    func aFreezeRestartsTheWait() {
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 112, lastReplyAt: 95, now: 112.5))
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 112, lastReplyAt: 95, now: 113))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 112, lastReplyAt: 95, now: 113.3))
    }

    @Test("with no mover, a move starts from the path the session was dialled on", arguments: [PathKind.lan, .tailnet, .punched, .relay])
    func aSessionWithoutAMoverMovesFromItsDialledPath(dialled: PathKind) {
        #expect(CarryOverPolicy.pathWhenMoveStarts(reported: .relay, dialled: dialled, hasMover: false) == dialled)
    }

    @Test("a route renewal inside a move keeps the path the mover reported")
    func aRenewalKeepsThePath() {
        #expect(CarryOverPolicy.pathWhenMoveStarts(reported: .relay, dialled: .lan, hasMover: true) == .relay)
        #expect(CarryOverPolicy.pathWhenMoveStarts(reported: .ipv6, dialled: .lan, hasMover: true) == .ipv6)
    }

    @Test("a prepared route is used within twenty seconds and dropped after")
    func preparedRouteGoesStale() {
        #expect(CarryOverPolicy.isFresh(preparedAt: 100, now: 115))
        #expect(!CarryOverPolicy.isFresh(preparedAt: 100, now: 121))
    }

    /// From a phone export of 2026-12-09: onto the relay at 51.877, onto a direct path at 52.914, given up at 53.216 on a Mac that had just answered.
    @Test func aSecondMoveBeforeTheAnswerGetsItsOwnWait() {
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 51.877, restartedAt: 52.914, lastReplyAt: 50, now: 53.216))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 51.877, restartedAt: 52.914, lastReplyAt: 50, now: 54.2))
    }

    /// From a phone log of 2026-12-14: onto the relay at 09.9, onto a direct path at 10.4, control channel dead from then on, redialled at 18.2.
    @Test func aMoveOffTheRelayThatTheMacNeverAnswersIsGivenUpAfterTwoSeconds() {
        let after = CarryOverPolicy.answerAfterDirectMove
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 10.4, restartedAt: nil, lastReplyAt: 10.2, now: 12.3, after: after))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 10.4, restartedAt: nil, lastReplyAt: 10.2, now: 12.5, after: after))
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 10.4, restartedAt: nil, lastReplyAt: 11, now: 30, after: after))
    }
}
