import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// One floating thing at a time, as with the panels.
    func openSpotlight() {
        withAnimation(Motion.settle) { openPanel = nil }
        model.showKeyboard = false
        showsSpotlight = true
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
