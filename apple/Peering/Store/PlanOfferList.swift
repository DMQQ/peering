import StoreKit
import SwiftUI

/// Pro monthly and Lifetime as two filled cards; the chosen one takes the blue.
struct PlanOfferList: View {
    @Environment(StoreManager.self) private var store
    @Binding var selection: PlanOffer?

    var body: some View {
        VStack(spacing: 10) {
            if let monthly = store.product(for: .subscription) {
                row(.subscription, title: String(localized: "Pro"), detail: monthlyDetail, price: monthly.displayPrice)
            }
            if let lifetime = store.product(for: .lifetime) {
                row(.lifetime, title: String(localized: "Lifetime"), detail: String(localized: "Yours to keep"), price: lifetime.displayPrice)
            }
        }
        .animation(Motion.tap, value: selection)
    }

    private var monthlyDetail: String {
        store.freeTrialDays.map { String(localized: "\($0) days free, then monthly") } ?? String(localized: "per month")
    }

    private func row(_ offer: PlanOffer, title: String, detail: String, price: String) -> some View {
        let isSelected = selection == offer
        return Button { selection = offer } label: {
            HStack(spacing: 14) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isSelected ? ColorPalette.accent : ColorPalette.ink.opacity(0.3))
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(ColorPalette.ink)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                }
                Spacer(minLength: 8)
                Text(price)
                    .font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(ColorPalette.ink)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                isSelected ? ColorPalette.accent.opacity(0.22) : ColorPalette.ink.opacity(0.07),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.98))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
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
