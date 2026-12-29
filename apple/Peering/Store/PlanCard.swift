import SwiftUI

/// One plan: its name and price in the display face, what the price buys under each.
struct PlanCard: View {
    let name: String
    let detail: String?
    let price: String
    let term: String
    let isSelected: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    /// The state blue taken down until small white text on it passes 4.5:1, which it does not on the plain blue.
    private static let selectedFill = ColorPalette.accent.mix(with: .black, by: 0.36)

    var body: some View {
        // Under each other at the accessibility sizes, where a name and a price no longer fit on one line.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            HStack(spacing: 14) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(isSelected ? Self.selectedFill : ColorPalette.ink.opacity(0.35), ColorPalette.ink)
                    .contentTransition(.symbolEffect(.replace))
                words(name, detail, alignment: .leading)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            words(price, term, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
                .monospacedDigit()
                .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(isSelected ? Self.selectedFill : ColorPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(Rectangle())
    }

    private func words(_ title: String, _ note: String?, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(title)
                .font(DisplayFont.display(.title2))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(ColorPalette.ink.opacity(isSelected ? 0.88 : 0.7))
                    .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
