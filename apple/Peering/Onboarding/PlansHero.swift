import SwiftUI

/// The top of the plans page: the app's own screen in the tour's phone, rising out of the bottom edge, with what Pro adds floating around it.
struct PlansHero: View {
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let screenWidth = size.height * 1.5 * PhoneStageMetrics.aspect

            PhoneDrawing(screenWidth: screenWidth) {
                Image("AppConnect")
                    .resizable()
                    .scaledToFill()
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .mask(
                LinearGradient(
                    stops: [.init(color: .black, location: 0.4), .init(color: .clear, location: 1)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .accessibilityHidden(true)
        }
        .clipped()
    }
}

#if DEBUG
#Preview {
    PlansHero()
        .frame(height: 320)
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}
#endif
