import Testing

@testable import PeeringKit

@Suite struct DockShownApplicationsTests {
    private let rows = DockApplicationOrder.rows(
        dock: ["a", "b", "c", "d"],
        running: ["x"],
        installed: ["a", "b", "c", "d"],
        runningBundles: ["c"],
        bundleIdentifier: { $0 }
    )

    @Test func thePersonsPinsComeInTheirOrderHoweverManyTheLimitAllows() {
        let shown = DockApplicationOrder.shown(from: rows, pinned: ["d", "x", "a"], usage: ["b": 9], limit: 2, bundleIdentifier: { $0 })
        #expect(shown.map(\.app) == ["d", "x", "a"])
        #expect(shown.map(\.isRunning) == [false, true, false])
    }

    @Test func aPinTheMacNoLongerOffersIsLeftOut() {
        let shown = DockApplicationOrder.shown(from: rows, pinned: ["gone", "b"], usage: [:], limit: nil, bundleIdentifier: { $0 })
        #expect(shown.map(\.app) == ["b"])
    }

    @Test func withoutPinsTheLimitKeepsWhatIsOpenThenTheMostUsed() {
        let shown = DockApplicationOrder.shown(from: rows, pinned: [], usage: ["d": 5, "b": 2], limit: 3, bundleIdentifier: { $0 })
        #expect(shown.map(\.app) == ["c", "x", "d"])
    }

    @Test func withoutPinsOrALimitEveryAppIsShownOpenOnesFirst() {
        let shown = DockApplicationOrder.shown(from: rows, pinned: [], usage: ["d": 5, "b": 2], limit: nil, bundleIdentifier: { $0 })
        #expect(shown.map(\.app) == ["c", "x", "d", "b", "a"])
        #expect(shown.map(\.isRunning) == [true, true, false, false, false])
    }

    @Test func aMacWithNoAppsShowsNone() {
        let none: [DockApplicationRow<String>] = []
        #expect(DockApplicationOrder.shown(from: none, pinned: ["a"], usage: [:], limit: nil, bundleIdentifier: { $0 }).isEmpty)
        #expect(DockApplicationOrder.shown(from: none, pinned: [], usage: [:], limit: nil, bundleIdentifier: { $0 }).isEmpty)
    }
}
