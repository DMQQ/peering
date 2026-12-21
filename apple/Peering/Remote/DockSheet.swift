import RemoteCore
import SwiftUI
import UIKit

struct DockSheet: Identifiable {
    let id: String
    let controls: [DockControl]
    let edits: [QuickAction]
    var applicationName: String? = nil
    /// Drawn with a thin divider at its leading edge: the first page of a group that follows another.
    var startsGroup = false
    var apps: [DockApp] = []

    var spokenName: String {
        if !apps.isEmpty { return String(localized: "Mac apps") }
        if let applicationName { return String(localized: "\(applicationName) shortcuts") }
        return controls.isEmpty ? String(localized: "Editing shortcuts") : String(localized: "Dock controls")
    }
}
