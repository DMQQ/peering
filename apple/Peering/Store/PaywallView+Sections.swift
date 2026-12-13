import PeeringKit
import StoreKit
import SwiftUI

extension PaywallView {
    var header: some View {
        VStack(spacing: 16) {
            Image(String(localized: "Pears"))
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 44)
                .frame(width: 84, height: 84)
                .glassSurface(in: Circle())
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text(reason.title)
                    .font(DisplayFont.display(32))
                    .tracking(-1.1)
                    .multilineTextAlignment(.center)

                // The plan the app states, not `relayPlan`: that is free with no receipt (a developer override, or before StoreKit answers), which put free-plan copy under Pro cards.
                Text(reason.detail(for: store.access.plan ?? .free))
                    .font(.subheadline)
                    .foregroundStyle(ColorPalette.onGlassSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                remainingMeter
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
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
            PlanOfferCards(selection: $chosen)
        }
    }

    @ViewBuilder
    var buyButton: some View {
        if let chosen, let product = store.product(for: chosen), let title = store.buttonTitle(for: chosen) {
            VStack(alignment: .leading, spacing: 10) {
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

                if awaitingApproval {
                    Text("Waiting for approval. This plan starts as soon as whoever has to approve it does, and nothing is charged until then.")
                        .font(.caption)
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

            }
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

    var footer: some View {
        VStack(spacing: 18) {
            if let note = restoreNote ?? store.purchaseError {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(store.purchaseError == nil ? ColorPalette.onGlassSecondary : ColorPalette.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 9) {
                Text("The subscription renews every month until cancelled, and you can cancel any time in your App Store settings. Lifetime is a single payment that does not renew. Payment is taken from your Apple Account when you confirm.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption2)
            .foregroundStyle(ColorPalette.onGlassTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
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
