import PeeringKit
import RemoteCore
import SwiftUI

/// The screen view's shortcuts panel, for the trackpad: the same sets, modifier bar and keys, sent to the Mac through the dock.
struct RemoteDockShortcutsPanel: View {
    @Environment(SessionModel.self) private var model

    @State private var contentHeight: CGFloat = 420

    /// As tall as its rows, and scrolling where the screen has less than that, as beside the rail in landscape.
    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            rows.onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: contentHeight)
    }

    private var rows: some View {
        VStack(spacing: 8) {
            ShortcutSets(
                application: applicationProfile.map { profile in
                    (profile.name, AnyView(ApplicationActionGrid(profile: profile) { sendKey($0, adding: $1) }))
                },
                functionKeys: AnyView(FunctionKeyGrid(
                    sendKey: { sendKey($0) },
                    sendAction: { model.press(keyCode: $0, modifiers: .topRowAction) }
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
        model.press(keyCode: keyCode, modifiers: extra)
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
