import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// The shortcuts panel's own Spotlight chord, and on Windows its Win key, the nearest thing to Spotlight there.
    var spotlightButton: some View {
        let isMac = model.hostPlatform == .mac
        let macro = Macro.defaults(for: model.hostPlatform).first { $0.id == (isMac ? "spotlight" : "start") }
        return RailButton(
            icon: "magnifyingglass",
            label: isMac ? String(localized: "Spotlight") : String(localized: "Start"),
            enabled: macro != nil
        ) {
            if let macro { model.run(macro) }
        }
    }

    /// The chord is the suggestion catalogue's, the only place it is written down. Windows has no equivalent key, so the button is off there.
    var missionControlButton: some View {
        let action = SuggestedActionCatalog.general.first { $0.id == "general.missioncontrol" }
        return RailButton(
            icon: "rectangle.3.group",
            label: String(localized: "Mission Control"),
            enabled: action != nil && model.hostPlatform == .mac
        ) {
            if let action { sendKey(keyCode: action.keyCode, modifiers: action.modifiers) }
        }
    }
}
