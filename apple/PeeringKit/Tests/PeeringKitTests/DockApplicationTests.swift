import Foundation
import Testing

@testable import PeeringKit

@Suite struct DockApplicationTests {
    @Test func theDocksAppsComeInItsOrderSkippingSpacersAndLinks() {
        let tiles: [[String: Any]] = [
            ["tile-data": ["bundle-identifier": "com.apple.Safari"]],
            ["tile-type": "spacer-tile", "tile-data": [String: Any]()],
            ["tile-data": ["bundle-identifier": "com.apple.Notes"]],
            ["tile-type": "url-tile", "tile-data": ["label": "Link"]],
            ["tile-data": ["bundle-identifier": "com.apple.Safari"]],
        ]
        #expect(DockPreferences.bundleIdentifiers(fromPersistentApps: tiles) == ["com.apple.Safari", "com.apple.Notes"])
    }

    @Test func anUnreadableValueGivesNoApps() {
        #expect(DockPreferences.bundleIdentifiers(fromPersistentApps: nil).isEmpty)
        #expect(DockPreferences.bundleIdentifiers(fromPersistentApps: "nonsense").isEmpty)
    }

    @Test func pinnedAppsLeadInTheDocksOrderAndRunningOnesFollow() {
        let rows = DockApplicationOrder.rows(
            dock: ["b", "a", "gone"],
            running: ["a", "c"],
            installed: ["b", "d"],
            bundleIdentifier: { $0 }
        )
        #expect(rows.map(\.app) == ["b", "a", "c"])
        #expect(rows.map(\.isRunning) == [false, true, true])
    }

    @Test func aHostWithoutADockStillShowsWhatIsRunning() {
        let rows = DockApplicationOrder.rows(dock: [], running: ["a", "c"], installed: ["b"], bundleIdentifier: { $0 })
        #expect(rows.map(\.app) == ["a", "c"])
    }

    @Test func anAppOpenWithoutAWindowStillCountsAsRunning() {
        let rows = DockApplicationOrder.rows(
            dock: ["b"],
            running: ["a"],
            installed: ["b", "c", "d"],
            runningBundles: ["b", "c"],
            bundleIdentifier: { $0 }
        )
        #expect(rows.map(\.app) == ["b", "a", "c"])
        #expect(rows.map(\.isRunning) == [true, true, true])
    }

    @Test func theRowIsOpenAppsFirstThenTheMostUsedUpToTheLimit() {
        let rows = DockApplicationOrder.rows(
            dock: ["a", "b", "c", "d", "e"],
            running: ["x"],
            installed: ["a", "b", "c", "d", "e"],
            runningBundles: ["c"],
            bundleIdentifier: { $0 }
        )
        let picked = DockApplicationOrder.picks(from: rows, usage: ["e": 9, "b": 4], limit: 4, bundleIdentifier: { $0 })
        #expect(picked.map(\.app) == ["c", "x", "e", "b"])
    }

    @Test func withNoUsageTheDocksOrderDecidesWhatFills() {
        let rows = DockApplicationOrder.rows(dock: ["a", "b", "c"], running: [], installed: ["a", "b", "c"], bundleIdentifier: { $0 })
        let picked = DockApplicationOrder.picks(from: rows, usage: [:], limit: 2, bundleIdentifier: { $0 })
        #expect(picked.map(\.app) == ["a", "b"])
    }

    @Test func usageIsCountedPerApp() {
        let defaults = UserDefaults(suiteName: "ApplicationUsageTests.\(UUID().uuidString)")!
        let usage = ApplicationUsage(hostID: "mac", defaults: defaults)
        usage.record("a")
        usage.record("a")
        usage.record("b")
        #expect(usage.counts == ["a": 2, "b": 1])
    }
}
