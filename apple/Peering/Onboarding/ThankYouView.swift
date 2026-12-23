import StoreKit
import SwiftUI

/// What a purchase ends on. No backdrop of its own: it takes the paywall's place on the sheet, or on the tour's dark page.
struct ThankYouView: View {
    let tier: StoreManager.Tier
    let onDismiss: () -> Void

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                photo
                VStack(alignment: .leading, spacing: 8) {
                    Text("You are on \(tier.name).")
                        .font(DisplayFont.display(34))
                        .tracking(-1.2)
                        .accessibilityAddTraits(.isHeader)
                    Text(tier.tagline)
                        .font(.subheadline)
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                PaywallBenefits()
                    .padding(.horizontal, 24)
            }
            .padding(.bottom, 16)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .ignoresSafeArea(edges: .top)
        .safeAreaInset(edge: .bottom) { actions }
        .onAppear { appeared = true }
    }

    private var photo: some View {
        Color.clear
            .frame(height: 430)
            .overlay {
                Image("OnboardingDesk")
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(appeared || reduceMotion ? 1 : 1.12)
                    .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 1.2), value: appeared)
            }
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.white, ColorPalette.accent)
                    .symbolEffect(.bounce, value: appeared)
                    .padding(20)
            }
            .accessibilityHidden(true)
    }

    private var actions: some View {
        VStack(spacing: 14) {
            WelcomePrimaryButton(title: String(localized: "Start using Peering"), action: onDismiss)
            Text("Questions or suggestions? [support@getpeering.app](mailto:support@getpeering.app)")
                .font(.caption2)
                .foregroundStyle(ColorPalette.onGlassTertiary)
                .tint(ColorPalette.onGlassSecondary)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }
}

#Preview {
    ThankYouView(tier: .pro, onDismiss: {})
        .preferredColorScheme(.dark)
}
