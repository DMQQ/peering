import SwiftUI

struct DockSheet: Identifiable {
    let id: String
    var items: [DockItem] = []
    var apps: [DockApp] = []
}

enum DockItem: Identifiable {
    case control(DockControl)
    case action(QuickAction)

    var id: String {
        switch self {
        case .control(let control): control.id
        case .action(let action): "action-\(action.id)"
        }
    }
}
