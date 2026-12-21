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

    /// The first page is the order people learned and does not move. The second holds what a phone reaches for most that is not one tap away: Esc, Spotlight and Mission Control.
    static let portraitCore: [DockControl] = [
        .sources, .keys, .trackpad, .clipboard, .files,
        .shortcuts, .escape, .spotlight, .missionControl, .mode,
    ]

    /// Spent only on the holes a wider dock would show on its last page, in pairs that make sense alone.
    static let portraitFillers: [DockControl] = [.tab, .delete, .up, .down, .left, .right]

    /// Whole pages at any width: a six-column phone showed one button and five holes on its second page.
    /// `hiding` for controls that would do nothing on the picture in front of them.
    static func portrait(columns: Int, hiding: Set<DockControl> = []) -> [DockControl] {
        let core = portraitCore.filter { !hiding.contains($0) }
        let spare = ChromeCapacity.fillers(toCompletePagesOf: columns, fixed: core.count, available: portraitFillers.count)
        return core.dropLast() + portraitFillers.prefix(spare) + core.suffix(1)
    }

    /// What a window or an app stream cannot show: Spotlight and Mission Control draw on the Mac's own screen, which that picture does not include.
    static let needsWholeScreen: Set<DockControl> = [.spotlight, .missionControl]
}
