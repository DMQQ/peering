import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    var shortcutsPanel: some View {
        VStack(spacing: 8) {
            if model.showKeyboard, !model.typedPreview.isEmpty {
                HStack {
                    Text(model.typedPreview)
                        .font(.system(.footnote, design: .monospaced))
                        .lineLimit(1)
                        // Head-truncate so the most-recently-typed characters stay visible
                        // when the preview is wider than the available space.
                        .truncationMode(.head)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            ZStack {
                if model.latchedModifiers.isEmpty {
                    ShortcutSets(
                        application: activeApplicationProfile.map { profile in
                            (profile.name, AnyView(applicationActions(profile)))
                        },
                        functionKeys: AnyView(functionKeyRow)
                    )
                    .transition(.opacity)
                } else {
                    ComboKeyPicker()
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .bottom)))
                }
            }
            .animation(Motion.settle, value: model.latchedModifiers.isEmpty)

            ModifierBar(large: true)

            arrowCluster
        }
        .padding(10)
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
