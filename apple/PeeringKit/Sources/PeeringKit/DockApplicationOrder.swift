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
        bundleIdentifier: (App) -> String?
    ) -> [DockApplicationRow<App>] {
        let sections = ApplicationSections(favourites: dock, running: running, installed: installed, bundleIdentifier: bundleIdentifier)
        let runningBundles = Set(running.compactMap(bundleIdentifier))
        let pinned = sections.favourites.map { app in
            DockApplicationRow(app: app, isRunning: bundleIdentifier(app).map(runningBundles.contains) ?? false)
        }
        return pinned + sections.running.map { DockApplicationRow(app: $0, isRunning: true) }
    }
}
