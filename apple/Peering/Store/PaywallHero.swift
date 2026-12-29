import SwiftUI

/// The paywall's photograph. Edge to edge and fading into the page under a sheet's title; in the tour, the same card every other page shows.
struct PaywallHero: View {
    var isCard = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// More in a sheet, where the title covers the lower part of the picture.
    private var least: CGFloat { isCard ? 110 : 140 }

    var body: some View {
        Color.clear
            // Takes what the words and the button leave. The least it takes decides whether both plans fit on a small phone.
            .frame(minHeight: least, idealHeight: least, maxHeight: .infinity)
            .overlay {
                Image("PaywallHero")
                    .resizable()
                    .scaledToFill()
            }
            // On the frame-sized view: the filled image is wider than the page, so it read as already travelling.
            .pageLag(isOn: isCard && !reduceMotion)
            .clipped()
            .mask {
                if isCard {
                    UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous)
                } else {
                    LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                }
            }
            .pageTurn(isOn: isCard && !reduceMotion)
            .accessibilityHidden(true)
    }
}
