import PeeringKit
import RemoteCore
import SwiftUI

/// The screen view's shortcuts panel, for the trackpad: the same sets, modifier bar and keys, sent to the Mac through the dock.
struct RemoteDockShortcutsPanel: View {
    @Environment(SessionModel.self) private var model

    var body: some View {
        VStack(spacing: 8) {
            ShortcutSets(
                application: applicationProfile.map { profile in
                    (profile.name, AnyView(ApplicationActionGrid(profile: profile) { sendKey($0, adding: $1) }))
                },
                functionKeys: AnyView(FunctionKeyGrid(
                    sendKey: { sendKey($0) },
                    sendAction: { code in
                        model.send(.keyDown(keyCode: code, modifiers: .topRowAction))
                        model.send(.keyUp(keyCode: code, modifiers: .topRowAction))
                    }
                ))
            )
            ModifierBar(large: true)
            ShortcutArrowCluster(
                sendKey: { sendKey($0) },
                onDelete: { model.handleBackspace() },
                onEnter: { model.pressReturn() }
            )
        }
        .padding(10)
    }

    private var applicationProfile: ApplicationProfile? {
        ApplicationActions.profile(forBundleID: model.shownApplication?.bundleID)
    }

    private func sendKey(_ keyCode: UInt16, adding extra: Modifiers = []) {
        let modifiers = extra.union(model.latchedModifiers)
        model.send(.keyDown(keyCode: keyCode, modifiers: modifiers))
        model.send(.keyUp(keyCode: keyCode, modifiers: modifiers))
    }
}

#if DEBUG
#Preview("Shortcuts") {
    RemoteDockShortcutsPanel()
        .frame(height: 240)
        .background(ColorPalette.backdrop)
        .previewEnvironment(.connected(.lan))
}
#endif
