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
}
