import PeeringKit
import StoreKit
import SwiftUI

extension PaywallView {
    var header: some View {
        VStack(spacing: 0) {
            PaywallHero(isCard: isTourPage)
                // Past the page's side margins, so the picture reaches the edges.
                .padding(.horizontal, -20)

            VStack(alignment: .leading, spacing: 6) {
                Text(shownReason.title(freeTrialDays: store.freeTrialDays))
                    .font(DisplayFont.display(30))
                    .tracking(-1)
                    .fixedSize(horizontal: false, vertical: true)

                // Free while the plan is not known: every door here but the tour's waits for the store, and the tour's words do not name a plan.
                Text(shownReason.detail(for: store.entitlement.plan ?? .free, freeTrialDays: store.freeTrialDays))
                    .font(.subheadline)
                    .foregroundStyle(ColorPalette.onGlassSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                remainingMeter
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Up into the fade, where the picture has already gone dark.
            .padding(.top, isTourPage ? 16 : -48)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var remainingMeter: some View {
        if case .runningLow(let remaining) = shownReason,
           case .daily(let allowance) = store.entitlement.relayLimit,
           allowance > 0 {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(ColorPalette.caution)
                        .frame(width: geo.size.width * min(1, max(0, remaining / allowance)))
                }
            }
            .frame(height: 6)
            .padding(.top, 4)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    var plans: some View {
        if store.products.isEmpty {
            if store.productsUnavailable {
                unavailableNotice
            } else {
                loadingPlaceholder
            }
        } else {
            PlanOfferList(selection: $chosen)
        }
    }

    @ViewBuilder
    var buyButton: some View {
        if let chosen, let product = store.product(for: chosen), let title = store.buttonTitle(for: chosen) {
            VStack(alignment: .leading, spacing: 10) {
                // What the button commits to, read before it is pressed.
                renewalLine(chosen, price: product.displayPrice)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(ColorPalette.ink)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)

                WelcomePrimaryButton(
                    title: store.isPurchasing ? String(localized: "Contacting the App Store…") : title
                ) {
                    Task {
                        switch await store.purchase(product) {
                        case .purchased:
                            justBought = .pro
                        case .pending:
                            awaitingApproval = true
                        case .cancelled:
                            break
                        case .failed:
                            break
                        }
                    }
                }
                .disabled(store.isPurchasing)
                // The button is one fixed height, so a title too long for it shrinks. It was cut short at the larger text sizes.
                .lineLimit(1)
                .minimumScaleFactor(0.4)

                if awaitingApproval {
                    Text("Waiting for approval. This plan starts as soon as whoever has to approve it does, and nothing is charged until then.")
                        .font(.caption)
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

            }
        }
    }

    /// What the button commits to, in one line above it.
    private func renewalLine(_ offer: PlanOffer, price: String) -> Text {
        switch offer {
        case .lifetime: Text("One payment. It does not renew.")
        case .subscription where store.freeTrialDays != nil: Text("Then \(price) a month, until you cancel.")
        case .subscription: Text("Renews every month. Cancel any time.")
        }
    }

    private var loadingPlaceholder: some View {
        HStack {
            Spacer()
            ProgressView()
            Spacer()
        }
        .padding(.vertical, 32)
    }

    private var unavailableNotice: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Prices could not be loaded")
                .font(.subheadline.weight(.semibold))

            Text("The App Store returned no products for this app. If you have subscribed before, restoring should bring it back. Otherwise it is usually temporary.")
                .font(.caption)
                .foregroundStyle(ColorPalette.onGlassSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                Task { await store.start() }
            } label: {
                Text("Try again").font(.footnote.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    /// What came of a purchase or a restore, over the button that was pressed.
    @ViewBuilder
    var outcomeNote: some View {
        if let note = store.purchaseError ?? restoreNote {
            Text(note)
                .font(.caption)
                .foregroundStyle(store.purchaseError == nil ? ColorPalette.onGlassSecondary : ColorPalette.danger)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
    }

    /// The two links a screen selling an auto-renewable subscription must carry, served by the relay from `Relay/site`.
    var legalLinks: some View {
        let layout = stacksLegalLinks ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 18))
        return layout {
            Button {
                Task {
                    restoreNote = nil
                    switch await store.restore() {
                    case .restored: justBought = store.boughtTier
                    case .nothingToRestore: restoreNote = String(localized: "No purchases to restore on this Apple Account.")
                    case .cancelled, .failed: break
                    }
                }
            } label: {
                legalLabel(Text("Restore purchases"))
            }
            .disabled(store.isPurchasing)
            Link(destination: Legal.privacy) { legalLabel(Text("Privacy Policy")) }
            Link(destination: Legal.terms) { legalLabel(Text("Terms of Use")) }
        }
        .font(.caption2)
        // Brightness, not the accent (which means "on").
        .foregroundStyle(ColorPalette.onGlassSecondary)
    }

    /// The gap above and the margin below are part of the label, and the hit area runs on down into the bar's bottom margin, so a link is 44 points to a finger and no taller to the eye.
    private func legalLabel(_ title: Text) -> some View {
        title
            .multilineTextAlignment(.center)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .contentShape(Rectangle())
            .minimumHitArea(alignment: .top)
    }
}
