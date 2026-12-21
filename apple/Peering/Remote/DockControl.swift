import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

enum DockControl: String, CaseIterable, Identifiable {
    case sources, keys, trackpad, clipboard, files, shortcuts, tab
    case left, up, down, right, delete
    case escape, spotlight, missionControl, mode

    var id: String { rawValue }

    static let navigation: [DockControl] = [.up, .down, .left, .right, .delete]

    /// What the dock offers, one group to a page. The tools come first because the apps page already ends in the two that lead them, and a page never mixes a group with another.
    static let portraitGroups: [[DockControl]] = [
        [.sources, .keys, .trackpad, .clipboard, .files, .shortcuts, .mode],
        [.escape, .tab, .delete, .spotlight, .missionControl],
        [.left, .up, .down, .right],
    ]

    static var portraitCount: Int { portraitGroups.reduce(0) { $0 + $1.count } }

    /// What a window or an app stream cannot show: Spotlight and Mission Control draw on the Mac's own screen, which that picture does not include.
    static let needsWholeScreen: Set<DockControl> = [.spotlight, .missionControl]
}
