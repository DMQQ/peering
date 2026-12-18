import PeeringKit
import SwiftUI

/// Shows the reconnect card without letting it flicker: a blip too short to matter never shows it, and once it has shown it finishes its steps and fades out as one piece, with a stall that returns meanwhile carrying on the same card.
struct ReconnectingOverlay<Card: View>: View {
    let stage: LinkRecoveryIndicator.Stage?
    /// False when the stage ended because the session did, in which case "Reconnected" would be a lie.
    let linkRecovered: Bool
    @ViewBuilder let card: (LinkRecoveryIndicator.Stage, _ isRecovered: Bool) -> Card

    /// A stage that clears sooner than this is never shown: it is a hiccup the link absorbed, not a reconnect.
    private static var showAfter: Duration { .milliseconds(450) }
    private static var finishHold: Duration { .milliseconds(550) }
    private static var fadeDuration: TimeInterval { 0.225 }
    private static var fadeIn: Animation { .timingCurve(0.22, 1, 0.36, 1, duration: 0.6) }
    private static var fadeOut: Animation { .easeInOut(duration: fadeDuration) }

    @State private var recovered: LinkRecoveryIndicator.Stage?
    /// Set once the stage has lasted `showAfter`; stays set through the finish and the fade, so a return of the stall meets a card that is already up.
    @State private var isShowing = false
    @State private var isVisible = false

    var body: some View {
        ZStack {
            if isShowing, let shown = stage ?? recovered {
                // Opacity driven by state, not a transition: the screen this sits in animates nothing of its own, so a transition arrived at full strength.
                card(shown, stage == nil).opacity(isVisible ? 1 : 0)
            }
        }
        .onChange(of: stage) { old, new in
            if new != nil {
                // Back before the card left: it stays, and its finish is called off.
                recovered = nil
                if isShowing { withAnimation(Self.fadeIn) { isVisible = true } }
                return
            }
            guard isShowing, linkRecovered, let old else { isShowing = false; isVisible = false; recovered = nil; return }
            recovered = old
        }
        .task(id: stage != nil) {
            guard stage != nil, !isShowing else { return }
            try? await Task.sleep(for: Self.showAfter)
            guard !Task.isCancelled else { return }
            isShowing = true
            withAnimation(Self.fadeIn) { isVisible = true }
        }
        .task(id: recovered) {
            guard recovered != nil else { return }
            try? await Task.sleep(for: Self.finishHold)
            guard !Task.isCancelled else { return }
            withAnimation(Self.fadeOut) { isVisible = false }
            try? await Task.sleep(for: .seconds(Self.fadeDuration))
            guard !Task.isCancelled else { return }
            recovered = nil
            isShowing = false
        }
    }
}
