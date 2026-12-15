import Foundation

/// One app in the phone's copy of the Dock.
public struct DockApplicationRow<App: Sendable>: Sendable {
    public let app: App
    public let isRunning: Bool
}

/// The order of the apps row: what the Mac's Dock has pinned, in its order, then what is running that the Dock does not hold. A pinned app that is not installed any more is left out.
public enum DockApplicationOrder {
    public static func rows<App: Sendable>(
        dock: [String],
        running: [App],
        installed: [App],
        runningBundles: Set<String> = [],
        bundleIdentifier: (App) -> String?
    ) -> [DockApplicationRow<App>] {
        let live = Set(running.compactMap(bundleIdentifier)).union(runningBundles)
        // An app with no window is not among the running sources, but the Dock still shows it as open.
        let openWithoutWindow = installed.filter { bundleIdentifier($0).map(live.contains) ?? false }
        let sections = ApplicationSections(favourites: dock, running: running + openWithoutWindow, installed: installed, bundleIdentifier: bundleIdentifier)
        let pinned = sections.favourites.map { app in
            DockApplicationRow(app: app, isRunning: bundleIdentifier(app).map(live.contains) ?? false)
        }
        return pinned + sections.running.map { DockApplicationRow(app: $0, isRunning: true) }
    }
}
