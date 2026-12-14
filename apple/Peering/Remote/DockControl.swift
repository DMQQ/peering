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
    static func portrait(columns: Int) -> [DockControl] {
        let spare = ChromeCapacity.fillers(toCompletePagesOf: columns, fixed: portraitCore.count, available: portraitFillers.count)
        return portraitCore.dropLast() + portraitFillers.prefix(spare) + portraitCore.suffix(1)
    }
}
