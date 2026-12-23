import SwiftUI

/// What any plan opens. Said once, above the two things to choose between, and again once one is bought.
struct PaywallBenefits: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row(String(localized: "Reach your Mac from any network"))
            row(String(localized: "Run terminals and coding agents"))
            row(String(localized: "Encrypted end to end, no account"))
        }
    }

    private func row(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "checkmark")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ColorPalette.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(ColorPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
