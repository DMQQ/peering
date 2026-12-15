import Foundation

/// One of the Mac's apps as the dock draws it: its icon, with a dot under it while it runs.
struct DockApp: Identifiable {
    let bundleIdentifier: String
    let title: String
    let icon: Data?
    let isRunning: Bool

    var id: String { bundleIdentifier }
}
