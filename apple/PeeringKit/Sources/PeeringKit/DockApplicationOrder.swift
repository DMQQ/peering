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

    /// The few the dock has room for: what is open first, then the rest, each group by how often it was opened (the Dock's own order breaks a tie). A row that fits everything is returned whole.
    public static func picks<App: Sendable>(
        from rows: [DockApplicationRow<App>],
        usage: [String: Int],
        limit: Int,
        bundleIdentifier: (App) -> String?
    ) -> [DockApplicationRow<App>] {
        func opened(_ row: DockApplicationRow<App>) -> Int { bundleIdentifier(row.app).flatMap { usage[$0] } ?? 0 }
        let indexed = rows.enumerated().sorted { left, right in
            if left.element.isRunning != right.element.isRunning { return left.element.isRunning }
            let (a, b) = (opened(left.element), opened(right.element))
            return a != b ? a > b : left.offset < right.offset
        }
        return Array(indexed.prefix(max(0, limit)).map(\.element))
    }

    /// What a dock shows: the person's own pins in their order when they set any, otherwise ``picks``. `limit` caps only the automatic choice, and `nil` shows every row: pins are a list the person made, which a dock pages or scrolls to hold.
    public static func shown<App: Sendable>(
        from rows: [DockApplicationRow<App>],
        pinned: [String],
        usage: [String: Int],
        limit: Int?,
        bundleIdentifier: (App) -> String?
    ) -> [DockApplicationRow<App>] {
        guard pinned.isEmpty else {
            return pinned.compactMap { pin in rows.first { bundleIdentifier($0.app) == pin } }
        }
        return picks(from: rows, usage: usage, limit: limit ?? rows.count, bundleIdentifier: bundleIdentifier)
    }
}
