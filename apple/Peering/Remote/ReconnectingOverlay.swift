import PeeringKit
import SwiftUI

/// Shows the reconnect card without letting it flicker: a blip too short to matter never shows it, and once it has shown it finishes its steps and fades out as one piece, with a stall that returns meanwhile carrying on the same card.
struct ReconnectingOverlay<Card: View>: View {
    let reconnect: SessionCover.Reconnect?
    /// False when the reconnect ended because the session did, in which case "Reconnected" would be a lie.
    let linkRecovered: Bool
    /// Told whenever the card goes up or comes down, which is later and rarer than a reconnect beginning.
    var shownChanged: (Bool) -> Void = { _ in }
    @ViewBuilder let card: (SessionCover.Reconnect, _ isRecovered: Bool) -> Card

    private static var finishHold: Duration { .milliseconds(550) }
    private static var fadeDuration: TimeInterval { 0.225 }
    private static var fadeIn: Animation { .timingCurve(0.22, 1, 0.36, 1, duration: 0.6) }
    private static var fadeOut: Animation { .easeInOut(duration: fadeDuration) }

    @Environment(\.scenePhase) private var scenePhase
    @State private var recovered: SessionCover.Reconnect?
    /// Set once the reconnect has lasted its wait; stays set through the finish and the fade, so a return of the stall meets a card that is already up.
    @State private var isShowing = false
    @State private var isVisible = false

    /// The wait is counted in front of the person: one that ran out while the app was away would put the card up the instant the app came back, with no grace for a return that is back at once. A picture already back needs no card at all.
    private var isWaitingToShow: Bool {
        guard let reconnect else { return false }
        return scenePhase != .background && !reconnect.pictureIsBack
    }

    var body: some View {
        ZStack {
            if isShowing, let shown = reconnect ?? recovered {
                // Opacity driven by state, not a transition: the screen this sits in animates nothing of its own, so a transition arrived at full strength.
                card(shown, reconnect == nil).opacity(isVisible ? 1 : 0)
            }
        }
        .onChange(of: isShowing, initial: true) { _, shown in shownChanged(shown) }
        .onDisappear { shownChanged(false) }
        .onChange(of: reconnect) { old, new in
            if new != nil {
                // Back before the card left: it stays, and its finish is called off.
                recovered = nil
                if isShowing { withAnimation(Self.fadeIn) { isVisible = true } }
                return
            }
            guard isShowing, linkRecovered, let old, !old.finishIsToldByCover else { isShowing = false; isVisible = false; recovered = nil; return }
            recovered = old
        }
        .task(id: isWaitingToShow) {
            guard isWaitingToShow, !isShowing, let reconnect else { return }
            if !reconnect.showsAtOnce {
                try? await Task.sleep(for: SessionCover.grace)
                guard !Task.isCancelled else { return }
            }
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
