import SwiftUI

extension SessionSurface {
    /// Pulling down follows the finger; pulling up past the open position stretches with growing resistance, so the sheet gives a little and then holds.
    private static func resisted(_ travel: CGFloat) -> CGFloat {
        if travel >= 0 { return travel }
        let limit: CGFloat = 36
        let stretch = (1 - 1 / (-travel * 0.55 / limit + 1)) * limit
        return -stretch
    }

    /// Every panel has the same one: drag it down to put it away, which leaves the picture free to use.
    var panelHandle: some View {
        Capsule()
            .fill(Color.white.opacity(0.32))
            .frame(width: 38, height: 5)
            .frame(maxWidth: .infinity)
            .frame(height: 20)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(Motion.settle) { closePanelByHandle() } }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .global)
                    .onChanged { drag in
                        // No animation: the panel must be exactly where the finger is.
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) { panelDragState.translation = Self.resisted(drag.translation.height) }
                    }
                    .onEnded { drag in
                        let closes = drag.predictedEndTranslation.height > 90 || drag.translation.height > 60
                        if closes, panelDragState.naturalHeight > 0 {
                            // Carried the rest of the way shut, then removed with no second animation on top.
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.9), completionCriteria: .logicallyComplete) {
                                panelDragState.translation = panelDragState.naturalHeight
                            } completion: {
                                var transaction = Transaction()
                                transaction.disablesAnimations = true
                                withTransaction(transaction) {
                                    closePanelByHandle()
                                    panelDragState.translation = 0
                                }
                            }
                        } else {
                            // A little spring on the way back, so letting go short of the threshold feels like a sheet settling.
                            withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
                                panelDragState.translation = 0
                                if closes { closePanelByHandle() }
                            }
                        }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Close panel", table: "Dictation"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { withAnimation(Motion.settle) { closePanelByHandle() } }
    }

    private func closePanelByHandle() {
        // Said before the panel changes: a portrait trackpad that was merely closed comes straight back.
        if openPanel == .trackpad { isTrackpadDismissed = true }
        openPanel = nil
    }
}
