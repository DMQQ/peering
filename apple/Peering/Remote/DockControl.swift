import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

enum DockControl: String, CaseIterable, Identifiable {
    case sources, keys, trackpad, clipboard, files, shortcuts, tab
    case arrows, delete
    case escape, enter, missionControl

    var id: String { rawValue }

    static let navigation: [DockControl] = [.arrows, .delete]

    /// What the dock offers, in order: the tools, then keys. The tools come first because the apps page already ends in the two that lead them.
    static let portraitGroups: [[DockControl]] = [
        [.sources, .keys, .trackpad, .clipboard, .files, .shortcuts],
        [.arrows, .escape, .tab, .enter, .delete, .missionControl],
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
        case .arrows: ArrowPad.title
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
        case .arrows: ArrowPad.symbol
        }
    }

    static var portraitCount: Int { portraitGroups.reduce(0) { $0 + $1.count } }

    /// What a window or an app stream cannot show: Mission Control draws on the Mac's own screen, which that picture does not include.
    static let needsWholeScreen: Set<DockControl> = [.missionControl]
}
