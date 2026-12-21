import RemoteCore
import SwiftUI
import UIKit

struct DockSheet: Identifiable {
    let id: String
    let controls: [DockControl]
    let edits: [QuickAction]
    var applicationName: String? = nil
    var apps: [DockApp] = []
}
