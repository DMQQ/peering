import SwiftUI

struct WelcomePrimaryButton: View {
    let title: String
    var action: () -> Void

    /// Taller and heavier than a stock control on purpose: at 44pt subheadline-semibold it read as a large link. Also applies to the paywall's buy button.
    private static let height: CGFloat = 54

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline.weight(.bold))
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: Self.height)
        }
        .buttonStyle(WelcomeButtonStyle())
        // Swapping the title without animating keeps it a label change, not a button that shrinks and grows.
        .animation(nil, value: title)
    }
}

/// `.borderedProminent` eases its fill over 0.2s, which over white on near-black is almost nothing and reads as busy. This shrinks and hapticks immediately, then returns on a spring (the press lands; the release gives).
private struct WelcomeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(ColorPalette.accent, in: Capsule())
            .foregroundStyle(.white)
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(
                configuration.isPressed
                    ? .easeOut(duration: 0.12)
                    : .spring(response: 0.34, dampingFraction: 0.7),
                value: configuration.isPressed
            )
            .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: configuration.isPressed) { _, pressed in
                pressed
            }
    }
}
