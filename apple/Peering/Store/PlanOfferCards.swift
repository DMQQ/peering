import StoreKit
import SwiftUI

/// Pro monthly and Lifetime as two rows. What either opens is told above them, once.
struct PlanOfferCards: View {
    @Environment(StoreManager.self) private var store
    @Binding var selection: PlanOffer?

    var body: some View {
        VStack(spacing: 10) {
            if let monthly = store.product(for: .subscription) {
                row(.subscription, title: String(localized: "Pro"), price: monthly.displayPrice, caption: String(localized: "per month"))
            }
            if let lifetime = store.product(for: .lifetime) {
                row(.lifetime, title: String(localized: "Lifetime"), price: lifetime.displayPrice, caption: String(localized: "one time"), badge: String(localized: "Best value"))
            }
        }
        .animation(Motion.tap, value: selection)
    }

    private func row(_ offer: PlanOffer, title: String, price: String, caption: String, badge: String? = nil) -> some View {
        let isSelected = selection == offer
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button { selection = offer } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isSelected ? ColorPalette.accent : ColorPalette.ink.opacity(0.3))
                    .contentTransition(.symbolEffect(.replace))
                Text(title)
                    .font(.headline)
                    .foregroundStyle(ColorPalette.ink)
                if let badge {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(ColorPalette.accent, in: Capsule())
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(price)
                        .font(DisplayFont.display(22))
                        .tracking(-0.6)
                        .foregroundStyle(ColorPalette.ink)
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 66)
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
