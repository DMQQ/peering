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
            ColorPalette.backdrop.ignoresSafeArea()
            TopGlow()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    plans
                    footer
                }
                .padding(.horizontal, 18)
                .padding(.top, 24)
                .padding(.bottom, 24)
            }
            // The sheet is dismissed by swiping it down, so a page that fits does not bounce.
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if justBought == nil {
                        buyButton
                    }

                    legalLinks
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(.ultraThinMaterial)
            }

            if let tier = justBought {
                ThankYouView(tier: tier, onDismiss: onDismiss)
                    .transition(.opacity)
            }
        }
        .animation(Motion.settle, value: justBought != nil)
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
