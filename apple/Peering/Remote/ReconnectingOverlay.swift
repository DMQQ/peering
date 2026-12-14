import PeeringKit
import SwiftUI

/// Keeps the reconnect card up for a moment after the link recovers, so the checklist is seen to finish instead of the card vanishing on its second step.
struct ReconnectingOverlay<Card: View>: View {
    let stage: LinkRecoveryIndicator.Stage?
    /// False when the stage ended because the session did, in which case "Reconnected" would be a lie.
    let linkRecovered: Bool
    @ViewBuilder let card: (LinkRecoveryIndicator.Stage, _ isRecovered: Bool) -> Card

    private static var finishHold: Duration { .milliseconds(900) }

    @State private var recovered: LinkRecoveryIndicator.Stage?

    var body: some View {
        ZStack {
            if let stage {
                card(stage, false).transition(.opacity)
            } else if let recovered {
                card(recovered, true).transition(.opacity)
            }
        }
        .animation(Motion.settle, value: stage == nil)
        .onChange(of: stage) { old, new in
            guard new == nil, linkRecovered, let old else { recovered = nil; return }
            recovered = old
        }
        .task(id: recovered) {
            guard recovered != nil else { return }
            try? await Task.sleep(for: Self.finishHold)
            guard !Task.isCancelled else { return }
            recovered = nil
        }
    }
}
