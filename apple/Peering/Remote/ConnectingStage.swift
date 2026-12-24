import SwiftUI

/// The Mac's blurred wallpaper over the whole screen with a drawn Mac in the middle, its screen showing the wallpaper sharp and `mark` over it. A Mac that has never sent one gets the mark alone, where the drawn Mac would be.
struct ConnectingStage<Mark: View>: View {
    let wallpaper: WallpaperStore.Prepared?
    var screenDim = 0.25
    var flash = 0.0
    /// Room kept clear under the Mac for content drawn over the stage, so the two do not overlap.
    var bottomReserve: CGFloat = 0
    var topReserve: CGFloat = 0
    @ViewBuilder var mark: () -> Mark

    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// The room the loaders keep above and below the Mac for their text. Both loaders use these, so the frame stays put when one replaces the other.
    static var textTop: CGFloat { 200 }
    static var textBottom: CGFloat { 250 }
    /// The gap from the bottom edge to the lowest control.
    static var bottomInset: CGFloat { 32 }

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
                    // Always centred: the room the text needs above and below only limits how big the Mac may be, so it never moves between loaders.
                    // A sideways phone has no room above and below for the text, which goes beside the Mac instead: the reserves left it a few points tall.
                    let isShort = verticalSizeClass == .compact
                    let halfRoom = max(min(proxy.size.height / 2 - topReserve, proxy.size.height / 2 - bottomReserve), 0)
                    let height = isShort
                        ? min(proxy.size.width * 0.44 / MacStageMetrics.aspect, proxy.size.height * 0.72 / 1.12)
                        : min(proxy.size.width * 0.84 / MacStageMetrics.aspect, halfRoom * 2 / 1.12)
                    MacDrawing(displayHeight: height) {
                        Image(decorative: wallpaper.sharp, scale: 1)
                            .resizable()
                            .scaledToFill()
                            .overlay(Color.black.opacity(screenDim))
                            .overlay(Color.white.opacity(flash))
                            .overlay { mark() }
                    }
                    .position(x: proxy.size.width * (isShort ? 0.25 : 0.5), y: proxy.size.height / 2)
                }
            }
            .transition(.opacity)
        } else {
            GeometryReader { proxy in
                mark().position(x: proxy.size.width * (verticalSizeClass == .compact ? 0.25 : 0.5), y: proxy.size.height / 2)
            }
        }
    }
}

extension View {
    /// Takes the right half on a sideways phone, where ``ConnectingStage`` draws the Mac in the left one.
    func besideStage(_ isBeside: Bool) -> some View {
        HStack(spacing: 0) {
            if isBeside { Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity) }
            frame(maxWidth: .infinity)
        }
    }
}
