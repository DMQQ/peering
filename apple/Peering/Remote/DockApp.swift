import Foundation

/// One of the Mac's apps as the dock draws it: its icon, with a dot under it while it runs.
struct DockApp: Identifiable {
    let bundleIdentifier: String
    let title: String
    let icon: Data?
    let isRunning: Bool

    var id: String { bundleIdentifier }
}

/// A cell of the dock's first page: the Apps panel, the keyboard, then the Mac's apps.
enum DockAppCell: Identifiable {
    case apps
    case keyboard
    case app(DockApp)

    var id: String {
        switch self {
        case .apps: "apps"
        case .keyboard: "keyboard"
        case .app(let app): app.id
        }
    }
}
