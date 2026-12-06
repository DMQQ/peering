import Testing

@testable import RemoteCore

@Suite("Carrying a LAN session onto the relay")
struct CarryOverPolicyTests {
    @Test("two seconds of LAN silence starts a carry-over, a shorter gap does not")
    func silenceStartsTheMove() {
        #expect(CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: 2.1, now: 100))
        #expect(!CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: 1.2, now: 100))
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

    @Test("a prepared route is used within twenty seconds and dropped after")
    func preparedRouteGoesStale() {
        #expect(CarryOverPolicy.isFresh(preparedAt: 100, now: 115))
        #expect(!CarryOverPolicy.isFresh(preparedAt: 100, now: 121))
    }
}
