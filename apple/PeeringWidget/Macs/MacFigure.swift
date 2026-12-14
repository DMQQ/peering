import SwiftUI
import WidgetKit

/// A paired Mac drawn as a small MacBook showing its own wallpaper, as the app's `MacThumbnail` draws it: lit and ringed
/// in blue while a session is open, grey while it sleeps.
struct MacFigure: View {
    let wallpaper: CGImage?
    let width: CGFloat
    var isAsleep = false

    var body: some View {
        let bezel = max(2, width * 0.025)
        let screenWidth = width - bezel * 2
        VStack(spacing: 0) {
            screen
                .saturation(isAsleep ? 0 : 1)
                .opacity(isAsleep ? 0.5 : 1)
                .frame(width: screenWidth, height: screenWidth / 1.6)
                .clipShape(RoundedRectangle(cornerRadius: width * 0.02, style: .continuous))
                .padding(bezel)
                .background(
                    .black,
                    in: UnevenRoundedRectangle(
                        topLeadingRadius: width * 0.06, bottomLeadingRadius: width * 0.02,
                        bottomTrailingRadius: width * 0.02, topTrailingRadius: width * 0.06, style: .continuous
                    )
                )
                .overlay {
                    UnevenRoundedRectangle(
                        topLeadingRadius: width * 0.06, bottomLeadingRadius: width * 0.02,
                        bottomTrailingRadius: width * 0.02, topTrailingRadius: width * 0.06, style: .continuous
                    )
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
                }
            UnevenRoundedRectangle(bottomLeadingRadius: width * 0.04, bottomTrailingRadius: width * 0.04, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.78), Color(white: 0.42)], startPoint: .top, endPoint: .bottom))
                .frame(width: width * 1.14, height: max(3, width * 0.045))
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var screen: some View {
        if let wallpaper {
            Image(decorative: wallpaper, scale: 1)
                .resizable()
                .scaledToFill()
        } else {
            LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)
        }
    }
}
