import StoreKit
import SwiftUI

/// What a purchase ends on. No backdrop of its own: it takes the paywall's place on the sheet, or on the tour's dark page.
struct ThankYouView: View {
    let tier: StoreManager.Tier
    let onDismiss: () -> Void

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            MirrorScene()
                .frame(maxHeight: 280)
                .frame(maxHeight: .infinity)

            VStack(spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.white, ColorPalette.accent)
                    .symbolEffect(.bounce, value: appeared)
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text("You are on \(tier.name).")
                        .font(DisplayFont.display(34))
                        .tracking(-1.2)
                        .accessibilityAddTraits(.isHeader)
                    Text(tier.tagline)
                        .font(.subheadline)
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                PaywallBenefits()
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 16)

            WelcomePrimaryButton(title: String(localized: "Start using Peering"), action: onDismiss)
                .padding(.top, 28)

            Text("Questions or suggestions? [support@getpeering.app](mailto:support@getpeering.app)")
                .font(.caption2)
                .foregroundStyle(ColorPalette.onGlassTertiary)
                .tint(ColorPalette.onGlassSecondary)
                .padding(.top, 14)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .onAppear {
            withAnimation(Motion.arrive.delay(0.2)) { appeared = true }
        }
    }
}

#Preview {
    ThankYouView(tier: .pro, onDismiss: {})
        .preferredColorScheme(.dark)
}
