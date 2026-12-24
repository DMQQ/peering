import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

enum DockControl: String, CaseIterable, Identifiable {
    case sources, keys, trackpad, clipboard, files, shortcuts, tab
    case left, up, down, right, delete
    case escape, enter, missionControl

    var id: String { rawValue }

    static let navigation: [DockControl] = [.up, .down, .left, .right, .delete]

    /// What the dock offers, in order: the tools, then keys. The tools come first because the apps page already ends in the two that lead them.
    static let portraitGroups: [[DockControl]] = [
        [.sources, .keys, .trackpad, .clipboard, .files, .shortcuts],
        [.escape, .tab, .enter, .delete, .missionControl],
        [.left, .up, .down, .right],
    ]

    var title: String {
        switch self {
        case .sources: String(localized: "Apps")
        case .keys: String(localized: "Keyboard")
        case .trackpad: String(localized: "Trackpad")
        case .clipboard: String(localized: "Clipboard")
        case .files: String(localized: "Files")
        case .shortcuts: String(localized: "Shortcuts")
        case .escape: "Esc"
        case .tab: "Tab"
        case .enter: String(localized: "Return")
        case .delete: String(localized: "Delete")
        case .missionControl: String(localized: "Mission Control")
        case .up: String(localized: "Up")
        case .down: String(localized: "Down")
        case .left: String(localized: "Left")
        case .right: String(localized: "Right")
        }
    }

    var symbol: String {
        switch self {
        case .sources: "square.grid.2x2"
        case .keys: "keyboard"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .clipboard: "doc.on.clipboard"
        case .files: "folder"
        case .shortcuts: "bolt"
        case .escape: "escape"
        case .tab: "arrow.right.to.line"
        case .enter: "return"
        case .delete: "delete.backward"
        case .missionControl: "rectangle.3.group"
        case .up: "chevron.up"
        case .down: "chevron.down"
        case .left: "chevron.left"
        case .right: "chevron.right"
        }
    }

    static var portraitCount: Int { portraitGroups.reduce(0) { $0 + $1.count } }

    /// What a window or an app stream cannot show: Mission Control draws on the Mac's own screen, which that picture does not include.
    static let needsWholeScreen: Set<DockControl> = [.missionControl]
}
