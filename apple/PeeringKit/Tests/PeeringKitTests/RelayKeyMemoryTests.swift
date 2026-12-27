import Testing
@testable import PeeringKit

struct RelayKeyMemoryTests {
    @Test func nothingIsKnownBeforeTheKeychainHasAnswered() {
        #expect(RelayKeyMemory().known == nil)
    }

    @Test func aKeyTheKeychainHoldsIsServedWithoutAskingAgain() {
        var memory = RelayKeyMemory()
        memory.keychainHolds("first")
        #expect(memory.known == "first")
    }

    @Test func aFailedReadIsNotRememberedAsNoKey() {
        var memory = RelayKeyMemory()
        _ = memory.readFailed()
        #expect(memory.known == nil)
        memory.keychainHolds("after unlock")
        #expect(memory.known == "after unlock")
    }

    @Test func aFailedReadLeavesAKeyAlreadyKnownInPlace() {
        var memory = RelayKeyMemory()
        memory.keychainHolds("kept")
        _ = memory.readFailed()
        #expect(memory.known == "kept")
    }

    @Test func aRunOfFailedReadsIsLoggedOnce() {
        var memory = RelayKeyMemory()
        let logged = (0..<5).map { _ in memory.readFailed() }
        #expect(logged == [true, false, false, false, false])
    }

    @Test func aFailureAfterAReadThatSucceededIsLoggedAgain() {
        var memory = RelayKeyMemory()
        let first = memory.readFailed()
        memory.keychainHolds("key")
        let afterSuccess = [memory.readFailed(), memory.readFailed()]
        #expect(first)
        #expect(afterSuccess == [true, false])
    }

    @Test func aNewerKeyReplacesTheOneKnown() {
        var memory = RelayKeyMemory()
        memory.keychainHolds("old")
        memory.keychainHolds("new")
        #expect(memory.known == "new")
    }
}
