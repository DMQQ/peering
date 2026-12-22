import SwiftUI

/// What a purchase opens, on the screen that asks for one before anything connects.
struct PaywallBenefits: View {
    var body: some View {
        VStack(spacing: 8) {
            row("network", String(localized: "Reach your Mac from any network"))
            row("terminal", String(localized: "Run terminals and coding agents"))
            row("lock", String(localized: "Encrypted end to end, no account"))
        }
    }

    private func row(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ColorPalette.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(ColorPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ColorPalette.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
