import Foundation

/// One of the Mac's apps as the dock draws it: its icon, with a dot under it while it runs.
struct DockApp: Identifiable {
    let bundleIdentifier: String
    let title: String
    let icon: Data?
    let isRunning: Bool

    var id: String { bundleIdentifier }
}

/// A cell of the dock's first page: the keyboard, the Mac's apps, and the button on to the controls.
enum DockAppCell: Identifiable {
    case keyboard
    case app(DockApp)
    case more

    var id: String {
        switch self {
        case .keyboard: "keyboard"
        case .app(let app): app.id
        case .more: "more"
        }
    }
}
