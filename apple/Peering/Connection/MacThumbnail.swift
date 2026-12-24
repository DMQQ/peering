import SwiftUI

/// A paired Mac as a small MacBook showing its own wallpaper. Its state is carried by the machine itself: lit with
/// an accent light while open, a green one while reachable, and dimmed to grey while it is not.
struct MacThumbnail: View {
    enum Status { case connected, online, offline }

    let hostID: String
    let status: Status
    /// The screen's width; everything else is drawn in proportion to it.
    var displayWidth: CGFloat = 46
    /// Off where the surface around it already says whether the Mac is up.
    var showsDot = true
    @State private var wallpaper: CGImage?

    var body: some View { AnyView(content) }

    /// Fills only, in proportions from ``MacStageMetrics``: ``MacDrawing``'s stroked lid, copied inside a list row's
    /// button, was in every crash of a broken incremental build, and fills cost nothing to keep.
    private var content: some View {
        let scale = displayWidth / 46
        let bezel = 2 * scale
        let displayHeight = displayWidth / MacStageMetrics.aspect
        let lidWidth = displayWidth + bezel * 2
        return VStack(spacing: 0) {
            screen
                .saturation(status == .offline ? 0 : 1)
                .opacity(status == .offline ? 0.45 : 1)
                .frame(width: displayWidth, height: displayHeight)
                .clipShape(RoundedRectangle(cornerRadius: 1.5 * scale, style: .continuous))
                .padding(bezel)
                .background(.black, in: UnevenRoundedRectangle(topLeadingRadius: 4 * scale, bottomLeadingRadius: 1.5 * scale, bottomTrailingRadius: 1.5 * scale, topTrailingRadius: 4 * scale, style: .continuous))
            UnevenRoundedRectangle(bottomLeadingRadius: 2 * scale, bottomTrailingRadius: 2 * scale, style: .continuous)
                .fill(LinearGradient(colors: [MacStageMetrics.baseTop.mix(with: .white, by: 0.25), MacStageMetrics.baseBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: lidWidth * MacStageMetrics.baseOverhang, height: 2.5 * scale)
        }
        .padding(4)
        .overlay(alignment: .bottomTrailing) {
            if status != .offline, showsDot {
                StatusDot(tint: status == .connected ? ColorPalette.accent : .green, size: 9)
                    .padding(1.5)
                    .background(ColorPalette.backdrop, in: Circle())
                    .offset(x: 3, y: 2)
            }
        }
        .animation(Motion.settle, value: status)
        .task(id: hostID) {
            let image = await WallpaperStore.thumbnail(hostID: hostID, maxPixels: max(240, Int(displayWidth * 3)))
            withAnimation(.easeOut(duration: 0.2)) { wallpaper = image }
            await WallpaperStore.prepareAhead(hostID: hostID)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var screen: some View {
        if let wallpaper {
            Image(decorative: wallpaper, scale: 1)
                .resizable()
                .scaledToFill()
                .transition(.opacity)
        } else {
            LinearGradient(colors: [.white.opacity(0.12), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)
        }
    }
}

#if DEBUG
#Preview("Open", traits: .sizeThatFitsLayout) {
    MacThumbnail(hostID: PreviewMacs.studio.id, status: .connected)
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Reachable", traits: .sizeThatFitsLayout) {
    MacThumbnail(hostID: PreviewMacs.laptop.id, status: .online)
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Not reachable", traits: .sizeThatFitsLayout) {
    MacThumbnail(hostID: PreviewMacs.office.id, status: .offline)
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
