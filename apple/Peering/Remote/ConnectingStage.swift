import PeeringKit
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
    @Environment(\.stageArrival) private var arrival

    /// The room the loaders keep above and below the Mac for their text. Both loaders use these, so the frame stays put when one replaces the other.
    static var textTop: CGFloat { 200 }
    static var textBottom: CGFloat { 250 }
    /// The gap from the bottom edge to the lowest control.
    static var bottomInset: CGFloat { 32 }
    /// The mark both loaders draw on the Mac's screen, or alone where the Mac would be.
    static var markDiameter: CGFloat { 58 }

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
                    .opacity(arrival.isInCard ? 0 : 1)
                GeometryReader { proxy in
                    // The display inside the site's MacBook frame, sized to the screen's width with room for the bezel and base.
                    // Always centred: the room the text needs above and below only limits how big the Mac may be, so it never moves between loaders.
                    // A sideways phone has no room above and below for the text, which goes beside the Mac instead: the reserves left it a few points tall.
                    let isShort = verticalSizeClass == .compact
                    let center = CGPoint(x: proxy.size.width * (isShort ? 0.25 : 0.5), y: proxy.size.height / 2)
                    // Left out when the words leave less room than the smallest Mac: shrunk to fit, it became a speck lying over the first step.
                    if let height = StageMacFit.displayHeight(
                        in: proxy.size, topReserve: topReserve, bottomReserve: bottomReserve, aspect: MacStageMetrics.aspect, isBeside: isShort
                    ) {
                        let travel = Self.travel(from: arrival, displayHeight: height, center: center, in: proxy.frame(in: .global))
                        MacDrawing(displayHeight: height) {
                            Image(decorative: wallpaper.sharp, scale: 1)
                                .resizable()
                                .scaledToFill()
                                .overlay(Color.black.opacity(arrival.isInCard ? 0 : screenDim))
                                .overlay(Color.white.opacity(flash))
                                .overlay { mark().opacity(arrival.isInCard ? 0 : 1) }
                        }
                        .scaleEffect(travel.scale, anchor: travel.anchor)
                        .offset(travel.offset)
                        .position(center)
                    }
                }
            }
            .transition(.opacity)
        } else {
            GeometryReader { proxy in
                let isShort = verticalSizeClass == .compact
                if StageMacFit.markFits(
                    diameter: Self.markDiameter, in: proxy.size, topReserve: topReserve, bottomReserve: bottomReserve, isBeside: isShort
                ) {
                    mark().position(x: proxy.size.width * (isShort ? 0.25 : 0.5), y: proxy.size.height / 2)
                }
            }
        }
    }
}

extension ConnectingStage {
    /// What puts the large Mac's screen exactly on the card's, so that one Mac travels and two never cross-fade.
    fileprivate static func travel(from arrival: StageArrival, displayHeight: CGFloat, center: CGPoint, in frame: CGRect) -> (scale: CGFloat, anchor: UnitPoint, offset: CGSize) {
        let width = displayHeight * MacStageMetrics.aspect
        let bezel = width * MacStageMetrics.bezel
        let base = (width + bezel * 2) * MacStageMetrics.baseHeight
        let total = displayHeight + bezel * 2 + base
        let anchor = UnitPoint(x: 0.5, y: total > 0 ? (bezel + displayHeight / 2) / total : 0.5)
        guard let source = arrival.source, !arrival.isLanded, width > 0 else { return (1, anchor, .zero) }
        // The screen sits above the view's middle by half the base under it.
        let screen = CGPoint(x: frame.minX + center.x, y: frame.minY + center.y - base / 2)
        return (source.width / width, anchor, CGSize(width: source.midX - screen.x, height: source.midY - screen.y))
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
