import RemoteCore
import SwiftUI

/// The shortcuts of one app's profile, as labelled key faces.
struct ApplicationActionGrid: View {
    let profile: ApplicationProfile
    let send: (UInt16, Modifiers) -> Void

    var body: some View {
        LazyVGrid(columns: ShortcutSets.columns, spacing: 8) {
            ForEach(profile.actions) { action in
                Button {
                    send(action.keyCode, action.modifiers)
                } label: {
                    LabelledKeyFace(keys: action.title, caption: action.label)
                }
                .buttonStyle(RailButtonStyle(scale: 0.86, haptic: true))
                // The keystroke is the visible label and the reason is not, so the reason is what gets spoken.
                .accessibilityLabel(action.detail)
            }
        }
    }
}
