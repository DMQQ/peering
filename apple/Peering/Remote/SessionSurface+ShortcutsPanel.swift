import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    var shortcutsPanel: some View {
        ShortcutsPanel(
            application: activeApplicationProfile.map { profile in
                (profile.name, AnyView(applicationActions(profile)))
            },
            functionKeys: AnyView(functionKeyRow),
            arrowCluster: AnyView(arrowCluster)
        )
    }

    var activeApplicationProfile: ApplicationProfile? {
        guard let activeSourceID = model.activeSourceID else { return nil }
        let bundleID = model.catalog?.all.first { $0.id == activeSourceID }?.bundleIdentifier
        return ApplicationActions.profile(forBundleID: bundleID)
    }

    func applicationActions(_ profile: ApplicationProfile) -> some View {
        ApplicationActionGrid(profile: profile) { sendKey(keyCode: $0, modifiers: $1) }
    }

    /// Two homes, because the phone holds no text: the sentence being typed is on the Mac, so sending
    /// the caret back through it is the only way to edit the middle of a line.
    /// F1 to F12, which a phone keyboard cannot send. Through ``sendKey(keyCode:modifiers:)``, so a
    /// latched modifier applies: ⌘ then F5 is VoiceOver, ⌃ then F2 the menu bar.
    var functionKeyRow: some View {
        FunctionKeyGrid(
            sendKey: { sendKey(keyCode: $0) },
            sendAction: { code in
                model.send(.keyDown(keyCode: code, modifiers: .topRowAction))
                model.send(.keyUp(keyCode: code, modifiers: .topRowAction))
            }
        )
    }

    var arrowCluster: some View {
        ShortcutArrowCluster(
            sendKey: { sendKey(keyCode: $0) },
            onDelete: { model.handleBackspace() },
            onEnter: { model.pressReturn() }
        )
    }
}
