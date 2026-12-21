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

    /// What the dock offers, in the pills it shows: the controls first, then the keys. Each pill pages on its own, so a group never shares a card with another.
    static let portraitControls: [DockControl] = [
        .sources, .keys, .trackpad, .clipboard, .files, .shortcuts, .spotlight, .missionControl, .mode,
    ]
    static let portraitKeys: [DockControl] = [.escape, .tab, .left, .up, .down, .right, .delete]

    static var portraitCount: Int { portraitControls.count + portraitKeys.count }

    /// `hiding` for controls that would do nothing on the picture in front of them.
    static func portraitGroups(hiding: Set<DockControl> = []) -> [[DockControl]] {
        [portraitControls, portraitKeys].map { $0.filter { !hiding.contains($0) } }
    }

    /// What a window or an app stream cannot show: Spotlight and Mission Control draw on the Mac's own screen, which that picture does not include.
    static let needsWholeScreen: Set<DockControl> = [.spotlight, .missionControl]
}
