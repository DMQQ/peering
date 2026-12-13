import StoreKit
import SwiftUI

/// (Where the screen offers it) Free, then Pro monthly and Lifetime as one-line rows. Pro's two benefits are written once in the Monthly row's note, since repeating them per plan made the choice look like a choice between feature lists.
struct PlanOfferCards: View {
    @Environment(StoreManager.self) private var store
    @Binding var selection: PlanOffer?
    var includesFree = false

    var body: some View {
        VStack(spacing: 14) {
            if includesFree {
                row(
                    nil,
                    title: String(localized: "Free"),
                    note: OnboardingView.freeLine,
                    price: nil,
                    caption: nil
                )
            }
            if let monthly = store.product(for: .subscription) {
                row(
                    .subscription,
                    title: String(localized: "Pro"),
                    note: String(localized: "Unlimited time away, the sharpest relay picture"),
                    price: monthly.displayPrice,
                    caption: String(localized: "per month")
                )
            }
            if let lifetime = store.product(for: .lifetime) {
                row(
                    .lifetime,
                    title: String(localized: "Lifetime"),
                    note: String(localized: "Everything in Pro, paid once"),
                    price: lifetime.displayPrice,
                    caption: String(localized: "one time"),
                    badge: String(localized: "Best value")
                )
            }
        }
        .animation(Motion.tap, value: selection)
    }

    private func row(_ offer: PlanOffer?, title: String, note: String, price: String?, caption: String?, badge: String? = nil) -> some View {
        let isSelected = selection == offer
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return Button { selection = offer } label: {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(isSelected ? ColorPalette.accent : ColorPalette.ink.opacity(0.35))
                    .contentTransition(.symbolEffect(.replace))

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(DisplayFont.display(22))
                        .tracking(-0.6)
                        .foregroundStyle(ColorPalette.ink)
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if let price, let caption {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(price)
                            .font(DisplayFont.display(26))
                            .tracking(-0.8)
                            .foregroundStyle(ColorPalette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(caption)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ColorPalette.onGlassTertiary)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                shape.strokeBorder(
                    isSelected ? AnyShapeStyle(ColorPalette.accent) : AnyShapeStyle(.white.opacity(0.16)),
                    lineWidth: isSelected ? 1.5 : 1
                )
            }
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(ColorPalette.accent, in: Capsule())
                        // Sits on the card's top edge, half outside it, like a tab.
                        .offset(x: -18, y: -10)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(RailButtonStyle(scale: 0.985))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

#if DEBUG
#Preview("Free selected, no products loaded") {
    @Previewable @State var selection: PlanOffer?
    PlanOfferCards(selection: $selection, includesFree: true)
        .padding()
        .background(ColorPalette.backdrop)
        .previewEnvironment()
}

#Preview("Nothing selected, no products loaded") {
    @Previewable @State var selection: PlanOffer? = .subscription
    PlanOfferCards(selection: $selection)
        .padding()
        .background(ColorPalette.backdrop)
        .previewEnvironment()
}
#endif
