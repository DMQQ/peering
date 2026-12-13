import Testing

@testable import RemoteCore

@Suite("One-shot callback: runs once and releases what it held")
struct OneShotCallbackTests {
    private final class Owner: @unchecked Sendable {
        var ended = OneShotCallback()
        var endCount = 0
    }

    @Test("it runs once however many times it is fired")
    func runsOnce() {
        let owner = Owner()
        owner.ended = OneShotCallback { owner.endCount += 1 }
        owner.ended.fire()
        owner.ended.fire()
        #expect(owner.endCount == 1)
        #expect(!owner.ended.isArmed)
    }

    @Test("an owner that its own callback holds strongly is freed once the callback has run")
    func ownerIsFreedAfterFiring() {
        weak var released: Owner?
        do {
            let owner = Owner()
            owner.ended = OneShotCallback { owner.endCount += 1 }
            released = owner
            owner.ended.fire()
        }
        #expect(released == nil, "the callback still holds its owner after running: every ended session would leak")
    }

    @Test("until it runs, the callback keeps its owner alive, so an end is never lost")
    func ownerIsKeptUntilFired() {
        weak var kept: Owner?
        var survivor: Owner?
        do {
            let owner = Owner()
            owner.ended = OneShotCallback { owner.endCount += 1 }
            kept = owner
        }
        #expect(kept != nil)
        survivor = kept
        survivor?.ended.fire()
        survivor = nil
        #expect(kept == nil)
    }

    @Test("an empty callback is not armed and firing it does nothing")
    func empty() {
        var callback = OneShotCallback()
        #expect(!callback.isArmed)
        callback.fire()
    }
}
