import PeeringKit
import RemoteCore
import SwiftUI

/// The keys that fit the app in front, then Enter, in one row under the thumb. The app's own key comes first (Back where none fits), the rest are its fixed shortcuts.
struct AppKeyRow: View {
    @Environment(SessionModel.self) private var model
    let count: Int
    /// Stacked as the rail's own buttons, Enter first, rather than a row of round keys.
    var inRail = false
    let send: (SuggestedAction) -> Void
    let pressReturn: () -> Void

    static let keySize: CGFloat = 46

    /// The app the keys were last chosen for: the frontmost app briefly reads as unknown while windows change, and the keys must not jump to Back and back.
    @State private var keptApplication: ActionSuggestionContext?

    /// Fixed per app, never the model's answer: keys that move under a thumb are worse than keys that are slightly less apt.
    private var actions: [SuggestedAction] {
        let application = model.shownApplication ?? keptApplication
        return SideKeyChoice.orbit(
            forBundleID: application?.bundleID,
            fallback: application.map { ActionSuggester.shared.steadyFallback(for: $0) } ?? [],
            count: count
        )
    }

    var body: some View {
        Group {
            if inRail {
                RailButton(icon: "return", label: String(localized: "Enter"), action: pressReturn)
                ForEach(actions, id: \.id) { action in
                    RailButton(icon: action.symbol, label: action.title) { send(action) }
                        .contextMenu {
                            Button(SideKeyChoice.back.title, systemImage: SideKeyChoice.back.symbol) { send(SideKeyChoice.back) }
                        }
                }
            } else {
                HStack(alignment: .center, spacing: ChromeMetrics.panelGap) {
                    ForEach(actions, id: \.id) { action in
                        key(action).transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                    QuickKeyButton(icon: "return", label: String(localized: "Enter"), caption: String(localized: "Enter"), action: pressReturn)
                }
            }
        }
        .animation(Motion.settle, value: actions.map(\.id))
        .onChange(of: model.shownApplication?.bundleID, initial: true) { _, bundleID in
            if bundleID != nil { keptApplication = model.shownApplication }
        }
    }

    private func key(_ action: SuggestedAction) -> some View {
        QuickKeyButton(
            icon: action.symbol, label: action.title, size: Self.keySize, caption: action.title,
            isSuggested: action.id != SideKeyChoice.back.id
        ) { send(action) }
        .contextMenu {
            Button(SideKeyChoice.back.title, systemImage: SideKeyChoice.back.symbol) { send(SideKeyChoice.back) }
        }
    }
}
