import PeeringKit
import StoreKit
import SwiftUI

extension PaywallView {
    var header: some View {
        VStack(spacing: 0) {
            PaywallHero(isCard: isTourPage)
                // Past the page's side margins, so the picture reaches the edges.
                .padding(.horizontal, -20)

            VStack(alignment: .leading, spacing: 8) {
                Text(reason.title(freeTrialDays: store.freeTrialDays))
                    .font(DisplayFont.display(34))
                    .tracking(-1.2)
                    .fixedSize(horizontal: false, vertical: true)

                // The plan the app states, not `relayPlan`: that is free with no receipt (a developer override, or before StoreKit answers), which put free-plan copy under Pro cards.
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(ColorPalette.onGlassSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                remainingMeter
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Up into the fade, where the picture has already gone dark.
            .padding(.top, isTourPage ? 18 : -48)
        }
        .frame(maxWidth: .infinity)
    }

    /// On a trial, when the reminder comes: the price and the cancelling are said over the button.
    private var subtitle: String {
        if isTrial, let days = store.freeTrialDays, let day = TrialReminder.day(trialDays: days) {
            return String(localized: "\(days) days free. A reminder on day \(day), if notifications are on.")
        }
        return reason.detail(for: store.access.plan ?? .free, freeTrialDays: store.freeTrialDays)
    }

    @ViewBuilder
    private var remainingMeter: some View {
        if case .runningLow(let remaining) = reason,
           let allowance = (store.access.plan ?? .free).allowanceSeconds,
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
                            if chosen == .subscription, let days = store.freeTrialDays {
                                await TrialReminderScheduler.schedule(trialDays: days)
                            }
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

    @ViewBuilder
    var footer: some View {
        if let note = restoreNote ?? store.purchaseError {
            Text(note)
                .font(.caption)
                .foregroundStyle(store.purchaseError == nil ? ColorPalette.onGlassSecondary : ColorPalette.danger)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The two links a screen selling an auto-renewable subscription must carry, served by the relay from `Relay/site`.
    var legalLinks: some View {
        HStack(spacing: 18) {
            Button("Restore purchases") {
                Task {
                    if await store.restore() {
                        restoreNote = nil
                        justBought = store.activeTier
                    } else if store.purchaseError == nil {
                        restoreNote = String(localized: "No purchases to restore on this Apple Account.")
                    }
                }
            }
            .disabled(store.isPurchasing)
            Link("Privacy Policy", destination: Legal.privacy)
            Link("Terms of Use", destination: Legal.terms)
        }
        .font(.caption2)
        // Brightness, not the accent (which means "on").
        .foregroundStyle(ColorPalette.onGlassSecondary)
    }
}
