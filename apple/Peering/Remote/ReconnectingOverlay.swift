import PeeringKit
import SwiftUI

/// Keeps the reconnect card up for a moment after the link recovers, so the checklist is seen to finish instead of the card vanishing on its second step.
struct ReconnectingOverlay<Card: View>: View {
    let stage: LinkRecoveryIndicator.Stage?
    /// False when the stage ended because the session did, in which case "Reconnected" would be a lie.
    let linkRecovered: Bool
    @ViewBuilder let card: (LinkRecoveryIndicator.Stage, _ isRecovered: Bool) -> Card

    private static var finishHold: Duration { .milliseconds(900) }
    private static var fadeDuration: TimeInterval { 0.45 }
    private static var fadeIn: Animation { .timingCurve(0.22, 1, 0.36, 1, duration: 0.6) }
    private static var fadeOut: Animation { .easeInOut(duration: fadeDuration) }

    @State private var recovered: LinkRecoveryIndicator.Stage?
    @State private var isVisible = false

    var body: some View {
        ZStack {
            if let shown = stage ?? recovered {
                // Opacity driven by state, not a transition: the screen this sits in animates nothing of its own, so a transition arrived at full strength.
                card(shown, stage == nil)
                    .opacity(isVisible ? 1 : 0)
                    .scaleEffect(isVisible ? 1 : 0.985)
            }
        }
        .onChange(of: stage) { old, new in
            guard new == nil, linkRecovered, let old else { recovered = nil; return }
            recovered = old
        }
        .onChange(of: stage != nil || recovered != nil, initial: true) { _, present in
            withAnimation(present ? Self.fadeIn : Self.fadeOut) { isVisible = present }
        }
        .task(id: recovered) {
            guard recovered != nil else { return }
            try? await Task.sleep(for: Self.finishHold)
            guard !Task.isCancelled else { return }
            withAnimation(Self.fadeOut) { isVisible = false }
            try? await Task.sleep(for: .seconds(Self.fadeDuration))
            guard !Task.isCancelled else { return }
            recovered = nil
        }
    }
}
