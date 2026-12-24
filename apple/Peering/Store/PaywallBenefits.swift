import SwiftUI

/// What any plan opens. Said once, above the two things to choose between, and again once one is bought.
struct PaywallBenefits: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            row("globe", String(localized: "Reach your Mac from any network, with no daily limit"))
            row("terminal", String(localized: "Run terminals and coding agents"))
            row("folder", String(localized: "Move files between your iPhone and Mac"))
            row("lock", String(localized: "Encrypted end to end, no account"))
        }
    }

    private func row(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ColorPalette.accent)
                .frame(width: 34)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(ColorPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
