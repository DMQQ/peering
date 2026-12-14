import SwiftUI

/// The Mac's blurred wallpaper over the whole screen with a drawn Mac in the middle, its screen showing the wallpaper sharp and `mark` over it. Nothing is drawn for a Mac that has never sent a wallpaper.
struct ConnectingStage<Mark: View>: View {
    let wallpaper: WallpaperStore.Prepared?
    var screenDim = 0.25
    var flash = 0.0
    /// Room kept clear under the Mac for content drawn over the stage, so the two do not overlap.
    var bottomReserve: CGFloat = 0
    var topReserve: CGFloat = 0
    @ViewBuilder var mark: () -> Mark

    /// The room the loaders keep above and below the Mac for their text. Both loaders use these, so the frame stays put when one replaces the other.
    static var textTop: CGFloat { 110 }
    static var textBottom: CGFloat { 330 }

    var body: some View {
        if let wallpaper {
            ZStack {
                // Inside a clear overlay so the filled image takes the screen's size instead of setting it.
                Color.clear
                    .overlay {
                        Image(decorative: wallpaper.blurred, scale: 1)
                            .resizable()
                            .scaledToFill()
                    }
                    .overlay(Color.black.opacity(0.45))
                    .clipped()
                    .ignoresSafeArea()
                GeometryReader { proxy in
                    // The display inside the site's MacBook frame, sized to the screen's width with room for the bezel and base.
                    let region = max(proxy.size.height - bottomReserve - topReserve, 0)
                    let height = min(proxy.size.width * 0.84 / MacStageMetrics.aspect, region * (bottomReserve == 0 && topReserve == 0 ? 0.45 : 0.7))
                    MacDrawing(displayHeight: height) {
                        Image(decorative: wallpaper.sharp, scale: 1)
                            .resizable()
                            .scaledToFill()
                            .overlay(Color.black.opacity(screenDim))
                            .overlay(Color.white.opacity(flash))
                            .overlay { mark() }
                    }
                    .position(x: proxy.size.width / 2, y: topReserve + region / 2)
                }
            }
            .transition(.opacity)
        }
    }
}
