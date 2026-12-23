import SwiftUI

/// The paywall's photograph, edge to edge and fading into the page under the title.
struct PaywallHero: View {
    var body: some View {
        Color.clear
            .frame(height: 320)
            .overlay {
                Image("PaywallHero")
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .accessibilityHidden(true)
    }
}
