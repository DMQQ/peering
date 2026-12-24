import Testing
@testable import PeeringKit

@Suite("SearchOpening")
struct SearchOpeningTests {
    @Test("a window or display is open once its picture is the one shown")
    func source() {
        let opening = SearchOpening.source("window:2")
        #expect(!opening.isOver(shownSourceID: "window:1", isLaunchPending: false, elapsed: 1))
        #expect(opening.isOver(shownSourceID: "window:2", isLaunchPending: false, elapsed: 1))
    }

    @Test("a launched app is open once the launch is no longer pending")
    func application() {
        let opening = SearchOpening.application("com.apple.Safari")
        #expect(!opening.isOver(shownSourceID: nil, isLaunchPending: true, elapsed: 3))
        #expect(opening.isOver(shownSourceID: nil, isLaunchPending: false, elapsed: 3))
    }

    @Test("an app raised on a shown display has nothing to wait for, so the note goes by itself")
    func raised() {
        #expect(!SearchOpening.raised.isOver(shownSourceID: "display:1", isLaunchPending: false, elapsed: 1))
        #expect(SearchOpening.raised.isOver(shownSourceID: "display:1", isLaunchPending: false, elapsed: 1.3))
    }

    @Test("the note neither flashes by nor stays forever")
    func bounds() {
        let opening = SearchOpening.source("window:2")
        #expect(!opening.isOver(shownSourceID: "window:2", isLaunchPending: false, elapsed: 0.2))
        #expect(opening.isOver(shownSourceID: "window:1", isLaunchPending: true, elapsed: PendingLaunches.timeout))
    }
}
