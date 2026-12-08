import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// Keys on an arc around the joystick, drawn as an overlay so the pointer column keeps its measured size. A long press on any of them sends Back.
/// A swipe toward the stick folds the arc to its first key alone, where Back always sat. Dragging that key up and around the stick opens it again, one key appearing at each step the finger passes.
struct JoystickOrbit: View {
    @Environment(SessionModel.self) private var model
    /// Degrees, counterclockwise from the right, one per key. The first is where the lone key sits while folded, and the rest open in order from it.
    let angles: [Double]
    let send: (SuggestedAction) -> Void

    @AppStorage(PreferenceKeys.foldsJoystickOrbit) private var isFolded = false
    /// How many keys a drag on the folded key has opened so far.
    @State private var revealedCount: Int?

    static let keySize: CGFloat = 46
    /// Clear of the stick's rim by more than a finger's edge, so a drag that starts at the rim still lands on the stick.
    static let radius: CGFloat = joystickRadius + 14 + keySize / 2

    /// The app the keys were last chosen for: the frontmost app briefly reads as unknown while windows change, and the keys must not jump to Back and back.
    @State private var keptApplication: ActionSuggestionContext?

    /// Fixed per app, never the model's answer: keys that move under a thumb are worse than keys that are slightly less apt.
    private var actions: [SuggestedAction] {
        let application = model.shownApplication ?? keptApplication
        return SideKeyChoice.orbit(
            forBundleID: application?.bundleID,
            fallback: application.map { ActionSuggester.shared.steadyFallback(for: $0) } ?? [],
            count: angles.count
        )
    }

    var body: some View {
        let visible = isFolded ? (revealedCount ?? 1) : angles.count
        let shown = Array(zip(actions, angles).prefix(visible))
        ZStack {
            ForEach(shown, id: \.0.id) { action, angle in
                key(action)
                    .simultaneousGesture(isFolded ? AnyGesture(open().map { _ in }) : AnyGesture(fold(at: angle).map { _ in }))
                    .offset(x: Self.radius * cos(angle * .pi / 180), y: -Self.radius * sin(angle * .pi / 180))
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(Motion.settle, value: shown.map(\.0.id))
        .animation(Motion.settle, value: isFolded)
        .animation(Motion.tap, value: revealedCount)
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

    /// Only the distance along the line from the stick through the key counts, so a sideways slip of the thumb does nothing.
    private func fold(at angle: Double) -> some Gesture {
        DragGesture(minimumDistance: 16).onEnded { drag in
            let radians = angle * .pi / 180
            let inward = -(drag.translation.width * cos(radians) - drag.translation.height * sin(radians))
            guard inward > 24 else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            isFolded = true
        }
    }

    /// The finger's angle around the stick, measured from the folded key toward the others, decides how many have opened. Past half, letting go keeps them open.
    private func open() -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { drag in
                let count = JoystickOrbitSweep.revealedCount(
                    angles: angles, radius: Self.radius,
                    translation: drag.translation
                )
                if count != revealedCount {
                    UISelectionFeedbackGenerator().selectionChanged()
                    revealedCount = count
                }
            }
            .onEnded { _ in
                if let revealedCount, revealedCount * 2 > angles.count {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    isFolded = false
                }
                revealedCount = nil
            }
    }
}
