import Foundation
import Testing

@testable import PeeringKit

@Suite struct PendingLaunchesTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    @Test func anAppAskedForIsPendingUntilItIsOnScreen() {
        var launches = PendingLaunches()
        launches.begin("a", at: start)
        #expect(launches.isPending("a", shownApplication: nil, at: start.addingTimeInterval(1)))
        #expect(!launches.isPending("a", shownApplication: "a", at: start.addingTimeInterval(1)))
    }

    @Test func aNewPictureEndsTheWaitBeforeTheCatalogueNamesItsApp() {
        var launches = PendingLaunches()
        launches.begin("a", at: start, showing: "window:1")
        #expect(launches.isPending("a", shownApplication: nil, shownSourceID: "window:1", at: start.addingTimeInterval(1)))
        // The Mac's list is coalesced for seconds, so the picture is a different source before any row says whose it is.
        #expect(!launches.isPending("a", shownApplication: nil, shownSourceID: "app:9", at: start.addingTimeInterval(1)))
    }

    @Test func aRequestThatIsNeverAnsweredStopsCountingAfterTheTimeout() {
        var launches = PendingLaunches()
        launches.begin("a", at: start)
        #expect(!launches.isPending("a", shownApplication: nil, at: start.addingTimeInterval(PendingLaunches.timeout + 0.1)))
    }

    @Test func anotherAppIsNotHeldByThisOne() {
        var launches = PendingLaunches()
        launches.begin("a", at: start)
        #expect(!launches.isPending("b", shownApplication: nil, at: start))
    }

    @Test func pruningDropsOnlyWhatHasTimedOut() {
        var launches = PendingLaunches()
        launches.begin("old", at: start)
        launches.begin("new", at: start.addingTimeInterval(7))
        launches.prune(at: start.addingTimeInterval(9))
        #expect(!launches.isPending("old", shownApplication: nil, at: start.addingTimeInterval(9)))
        #expect(launches.isPending("new", shownApplication: nil, at: start.addingTimeInterval(9)))
    }
}
