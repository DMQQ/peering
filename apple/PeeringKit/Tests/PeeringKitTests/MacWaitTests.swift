import PeeringKit
import Testing

struct MacWaitTests {
    private let start = ContinuousClock.now

    private func waiting(for hostID: String) -> MacWait {
        var wait = MacWait()
        _ = wait.begin(hostID: hostID, at: start)
        return wait
    }

    @Test func onlyTheTappedMacIsLookedFor() {
        let wait = waiting(for: "studio")
        #expect(wait.status(of: "studio") == .looking)
        #expect(wait.status(of: "laptop") == nil)
    }

    @Test func nothingIsLookedForBeforeATap() {
        #expect(MacWait().status(of: "studio") == nil)
    }

    @Test func theTimerIsSetForThePatienceFromTheTap() {
        var wait = MacWait()
        let deadline = wait.begin(hostID: "studio", at: start)
        #expect(deadline == start + MacWait.patience)
    }

    @Test func theMacIsDialledWhenItIsListedAndTheWaitIsOver() {
        var wait = waiting(for: "studio")
        let toDial = wait.listed(["laptop", "studio"])
        #expect(toDial == "studio")
        #expect(wait.status(of: "studio") == nil)
    }

    @Test func aListWithoutTheMacChangesNothing() {
        var wait = waiting(for: "studio")
        let toDial = wait.listed(["laptop"])
        #expect(toDial == nil)
        #expect(wait.status(of: "studio") == .looking)
    }

    @Test func theWaitEndsAsNotFoundOnceThePatienceIsSpent() {
        var wait = waiting(for: "studio")
        wait.timeRanOut(at: start + MacWait.patience)
        #expect(wait.status(of: "studio") == .notFound)
    }

    @Test func aTimerFiringEarlyDoesNotEndTheWait() {
        var wait = waiting(for: "studio")
        wait.timeRanOut(at: start + MacWait.patience - .seconds(1))
        #expect(wait.status(of: "studio") == .looking)
    }

    @Test func aTimerLeftFromAnEarlierTapDoesNotEndTheNewWait() {
        var wait = waiting(for: "studio")
        _ = wait.begin(hostID: "laptop", at: start + .seconds(15))
        wait.timeRanOut(at: start + MacWait.patience)
        #expect(wait.status(of: "laptop") == .looking)
        #expect(wait.status(of: "studio") == nil)
    }

    @Test func aMacGivenUpOnIsNotDialledWhenItTurnsUpButItsLineIsTakenDown() {
        var wait = waiting(for: "studio")
        wait.timeRanOut(at: start + MacWait.patience)
        let toDial = wait.listed(["studio"])
        #expect(toDial == nil)
        #expect(wait.status(of: "studio") == nil)
    }

    @Test func cancellingEndsTheWaitAndALateTimerSaysNothing() {
        var wait = waiting(for: "studio")
        wait.clear()
        wait.timeRanOut(at: start + MacWait.patience)
        #expect(wait.status(of: "studio") == nil)
    }

    @Test func lookingAgainAfterNotFoundStartsAFreshWait() {
        var wait = waiting(for: "studio")
        wait.timeRanOut(at: start + MacWait.patience)
        let again = start + .seconds(60)
        let deadline = wait.begin(hostID: "studio", at: again)
        #expect(deadline == again + MacWait.patience)
        #expect(wait.status(of: "studio") == .looking)
    }
}
