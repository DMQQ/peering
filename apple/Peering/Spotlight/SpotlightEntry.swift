import PeeringKit
import RemoteCore
import UIKit

/// A search result with what the panel needs to draw it and what a tap does.
struct SpotlightEntry: Identifiable {
    enum Action {
        case raise(CaptureSourceDescriptor)
        case launch(InstalledApplicationDescriptor)
        case show(CaptureSourceDescriptor)
        case desktop(display: UInt32, index: Int)
        case open(InAppBannerTarget)
        case press(keyCode: UInt16, modifiers: Modifiers)
        /// Asked about first, so not a plain key press.
        case quit
        case macro(Macro)
        case lock
        case file(RemoteFileMatch)
        /// Something only the session screen can do.
        case surface(@MainActor () -> Void)
    }

    let item: SpotlightItem
    let symbol: String
    var iconPNGData: Data?
    let action: Action

    var id: String { item.id }

    init(_ id: String, _ kind: SpotlightItem.Kind, _ title: String, subtitle: String? = nil, symbol: String, iconPNGData: Data? = nil, action: Action) {
        item = SpotlightItem(id: id, kind: kind, title: title, subtitle: subtitle)
        self.symbol = symbol
        self.iconPNGData = iconPNGData
        self.action = action
    }
}
