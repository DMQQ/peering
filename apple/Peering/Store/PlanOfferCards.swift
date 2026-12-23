import StoreKit
import SwiftUI

/// Pro monthly and Lifetime as two rows. What either opens is told above them, once.
struct PlanOfferCards: View {
    @Environment(StoreManager.self) private var store
    @Binding var selection: PlanOffer?

    var body: some View {
        // Side by side while both titles and prices fit, stacked at large type sizes.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { cards }
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) { cards }
        }
        .animation(Motion.tap, value: selection)
    }

    @ViewBuilder
    private var cards: some View {
        if let monthly = store.product(for: .subscription) {
            card(.subscription, title: String(localized: "Pro"), price: monthly.displayPrice, period: String(localized: "per month"), promise: String(localized: "Cancel any time"))
        }
        if let lifetime = store.product(for: .lifetime) {
            card(.lifetime, title: String(localized: "Lifetime"), price: lifetime.displayPrice, period: String(localized: "one time"), promise: String(localized: "Yours to keep"), badge: String(localized: "Best value"))
        }
    }

    private func card(_ offer: PlanOffer, title: String, price: String, period: String, promise: String, badge: String? = nil) -> some View {
        let isSelected = selection == offer
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button { selection = offer } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(ColorPalette.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(isSelected ? ColorPalette.accent : ColorPalette.ink.opacity(0.3))
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(price)
                    .font(DisplayFont.display(32))
                    .tracking(-1)
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(1)
                    .padding(.top, 8)
                Text(period)
                    .font(.caption)
                    .foregroundStyle(ColorPalette.onGlassSecondary)
                Text(promise)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(ColorPalette.ink)
                    .padding(.top, 10)
                // Both cards reserve the badge's line, so their text stays level.
                Text(badge ?? " ")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(badge == nil ? Color.clear : ColorPalette.accent, in: Capsule())
                    .padding(.top, 6)
                    .accessibilityHidden(badge == nil)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // Filled, not outlined: the chosen one takes the state blue as its tone.
            .background(isSelected ? ColorPalette.accent.opacity(0.24) : ColorPalette.ink.opacity(0.07), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(RailButtonStyle(scale: 0.98))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

#if DEBUG
#Preview("Nothing selected, no products loaded") {
    @Previewable @State var selection: PlanOffer? = .subscription
    PlanOfferCards(selection: $selection)
        .padding()
        .background(ColorPalette.backdrop)
        .previewEnvironment()
}
#endif
