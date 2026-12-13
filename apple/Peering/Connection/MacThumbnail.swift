import SwiftUI

/// A paired Mac as a small MacBook showing its own wallpaper. Its state is carried by the machine itself: lit and
/// ringed in the accent while open, lit with a green light while reachable, and dimmed to grey while it is not.
struct MacThumbnail: View {
    enum Status { case connected, online, offline }

    let hostID: String
    let status: Status
    @State private var wallpaper: CGImage?

    private static let displayWidth: CGFloat = 46
    private static let bezel: CGFloat = 2

    var body: some View { AnyView(content) }

    /// Fills only, in proportions from ``MacStageMetrics``: ``MacDrawing``'s stroked lid, copied inside a list row's
    /// button, was in every crash of a broken incremental build, and fills cost nothing to keep.
    private var content: some View {
        let displayHeight = Self.displayWidth / MacStageMetrics.aspect
        let lidWidth = Self.displayWidth + Self.bezel * 2
        return VStack(spacing: 0) {
            screen
                .saturation(status == .offline ? 0 : 1)
                .opacity(status == .offline ? 0.45 : 1)
                .frame(width: Self.displayWidth, height: displayHeight)
                .clipShape(RoundedRectangle(cornerRadius: 1.5, style: .continuous))
                .padding(Self.bezel)
                .background(.black, in: UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 1.5, bottomTrailingRadius: 1.5, topTrailingRadius: 4, style: .continuous))
            UnevenRoundedRectangle(bottomLeadingRadius: 2, bottomTrailingRadius: 2, style: .continuous)
                .fill(LinearGradient(colors: [MacStageMetrics.baseTop.mix(with: .white, by: 0.25), MacStageMetrics.baseBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: lidWidth * MacStageMetrics.baseOverhang, height: 2.5)
        }
        .padding(4)
        .background {
            if status == .connected {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(ColorPalette.accent.opacity(0.16))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).inset(by: 0.5).stroke(ColorPalette.accent.opacity(0.7), lineWidth: 1))
                    .shadow(color: ColorPalette.accent.opacity(0.45), radius: 8)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if status != .offline {
                StatusDot(tint: status == .connected ? ColorPalette.accent : .green, size: 9)
                    .padding(1.5)
                    .background(ColorPalette.backdrop, in: Circle())
                    .offset(x: 3, y: 2)
            }
        }
        .animation(Motion.settle, value: status)
        .task(id: hostID) {
            let image = await WallpaperStore.thumbnail(hostID: hostID)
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
