import StoreKit
import SwiftUI

/// Pro monthly and Lifetime, one card each. The chosen card is filled with the state blue, the other keeps the tone of a card.
struct PlanOfferList: View {
    @Environment(StoreManager.self) private var store
    @Binding var selection: PlanOffer?

    var body: some View {
        VStack(spacing: 8) {
            if let monthly = store.product(for: .subscription) {
                card(.subscription, PlanCard(
                    name: String(localized: "Pro"),
                    detail: store.freeTrialDays.map { String(localized: "\($0) days free, then monthly") },
                    price: monthly.displayPrice,
                    term: String(localized: "per month"),
                    isSelected: selection == .subscription
                ))
            }
            if let lifetime = store.product(for: .lifetime) {
                card(.lifetime, PlanCard(
                    name: String(localized: "Lifetime"),
                    detail: String(localized: "Yours to keep"),
                    price: lifetime.displayPrice,
                    term: String(localized: "One payment"),
                    isSelected: selection == .lifetime
                ))
            }
        }
        .animation(Motion.tap, value: selection)
    }

    private func card(_ offer: PlanOffer, _ label: PlanCard) -> some View {
        Button { selection = offer } label: { label }
            .buttonStyle(RailButtonStyle(scale: 0.98))
            .accessibilityAddTraits(selection == offer ? [.isSelected] : [])
    }
}

#if DEBUG
#Preview("Nothing selected, no products loaded") {
    @Previewable @State var selection: PlanOffer? = .subscription
    PlanOfferList(selection: $selection)
        .padding()
        .background(ColorPalette.backdrop)
        .previewEnvironment()
}
#endif
