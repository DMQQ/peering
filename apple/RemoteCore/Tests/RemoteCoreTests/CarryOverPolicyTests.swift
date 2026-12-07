import Testing

@testable import RemoteCore

@Suite("Carrying a LAN session onto the relay")
struct CarryOverPolicyTests {
    @Test("two missed pings of LAN silence start a carry-over, one lost pong does not")
    func silenceStartsTheMove() {
        #expect(CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: 2.3, now: 100))
        #expect(!CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: 1.9, now: 100))
        #expect(!CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: nil, now: 100))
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

    @Test("a move onto the relay with no reply for 2.5 seconds is given up")
    func unansweredMoveIsGivenUp() {
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 100, lastReplyAt: 95, picturesArriving: false, now: 102.6))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: nil, lastReplyAt: nil, picturesArriving: false, now: 103))
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 100, lastReplyAt: 95, picturesArriving: false, now: 102))
    }

    @Test("a move the Mac answered, or no move at all, is left alone")
    func answeredMoveIsKept() {
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 100, lastReplyAt: 101, picturesArriving: false, now: 110))
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: nil, restartedAt: nil, lastReplyAt: nil, picturesArriving: false, now: 110))
    }

    @Test("pictures arriving over the relay mean the Mac followed the move, however late its pongs")
    func picturesProveTheMove() {
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 100, lastReplyAt: 95, picturesArriving: true, now: 105))
    }

    @Test("time frozen in the background is not the Mac's silence: the wait runs from the resume")
    func aFreezeRestartsTheWait() {
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 112, lastReplyAt: 95, picturesArriving: false, now: 112.5))
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 112, lastReplyAt: 95, picturesArriving: false, now: 114))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: 112, lastReplyAt: 95, picturesArriving: false, now: 114.6))
    }

    @Test("a prepared route is used within twenty seconds and dropped after")
    func preparedRouteGoesStale() {
        #expect(CarryOverPolicy.isFresh(preparedAt: 100, now: 115))
        #expect(!CarryOverPolicy.isFresh(preparedAt: 100, now: 121))
    }
}
