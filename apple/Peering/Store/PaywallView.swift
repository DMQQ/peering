import PeeringKit
import StoreKit
import SwiftUI

struct PaywallView: View {

    @Environment(StoreManager.self) var store
    var reason: Reason = .upgrade
    var onDismiss: () -> Void

    @State var chosen: PlanOffer? = .subscription

    /// Not `store.activeTier`, which is also set for an existing subscriber who opened the upgrade door: only a plan that became active while this sheet was open sets this.
    @State var justBought: StoreManager.Tier?

    @State var awaitingApproval = false

    @State var restoreNote: String?

    var body: some View {
        ZStack {
            // One or the other: the confirmation has no backdrop of its own to hide a paywall under it.
            if let tier = justBought {
                ThankYouView(tier: tier, onDismiss: onDismiss)
                    .transition(.opacity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        header
                        if case .trial = reason { PaywallBenefits() }
                        plans
                        footer
                    }
                    .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                }
                // The sheet is dismissed by swiping it down, so a page that fits does not bounce.
                .scrollBounceBehavior(.basedOnSize)
                .ignoresSafeArea(edges: .top)
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 10) {
                        buyButton

                        legalLinks
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
                }
            }
        }
        .animation(Motion.settle, value: justBought != nil)
        // The system's own sheet, as the pairing and unlock sheets: on iOS 26 it floats as glass.
        .presentationDetents([.fraction(0.86), .large])
        .presentationDragIndicator(.visible)
        .task { await store.start() }
        // An approved Ask to Buy, a renewal and a restore all land here via `Transaction.updates`: nothing left to sell.
        .onChange(of: store.activeTier) { _, tier in
            guard let tier else { return }
            awaitingApproval = false
            justBought = tier
        }
        .onAppear { Analytics.paywallShown(reason: reason.analyticsName) }
        .onDisappear { if justBought == nil { Analytics.paywallDismissed(reason: reason.analyticsName) } }
    }
}

// MARK: - The session the relay ended

#if DEBUG
#Preview("Upgrade") {
    PaywallView(onDismiss: {})
        .previewEnvironment()
}

#Preview("Quota exhausted") {
    PaywallView(reason: .quotaExhausted, onDismiss: {})
        .previewEnvironment()
}

#Preview("Running low, four minutes left") {
    PaywallView(reason: .runningLow(remaining: 240), onDismiss: {})
        .previewEnvironment()
}
#endif
