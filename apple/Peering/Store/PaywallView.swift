import PeeringKit
import StoreKit
import SwiftUI

struct PaywallView: View {

    @Environment(StoreManager.self) var store
    var reason: Reason = .upgrade
    var onDismiss: () -> Void
    /// The last page of the tour rather than a sheet.
    var isTourPage = false
    /// A tour page is built before it is reached, so being built is not being shown.
    var isShown = true

    @State private var wasShown = false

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
                // Fixed where it fits, which the photograph makes sure of by giving up height; scrolling
                // only for the largest text sizes.
                ViewThatFits(in: .vertical) {
                    page
                    ScrollView { page }
                }
                .ignoresSafeArea(edges: .top)
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 10) {
                        buyButton

                        legalLinks
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
                    .background(ColorPalette.backdrop)
                }
            }
        }
        .animation(Motion.settle, value: justBought != nil)
        .presentationDetents([.large])
        // Opaque, unlike the other sheets: glass greyed the page and left the buy bar a black band on it.
        .presentationBackground(ColorPalette.backdrop)
        .presentationDragIndicator(.visible)
        .task { await store.start() }
        // An approved Ask to Buy, a renewal and a restore all land here via `Transaction.updates`: nothing left to sell.
        .onChange(of: store.activeTier) { _, tier in
            guard let tier else { return }
            awaitingApproval = false
            justBought = tier
        }
        .onChange(of: isShown, initial: true) { _, shown in
            guard shown, !wasShown else { return }
            wasShown = true
            Analytics.paywallShown(reason: reason.analyticsName)
        }
        .onDisappear { if wasShown, justBought == nil { Analytics.paywallDismissed(reason: reason.analyticsName) } }
    }
}

extension PaywallView {
    private var page: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            plans
            PaywallBenefits()
            footer
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    var isTrial: Bool {
        if case .trial = reason { return true }
        return false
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
