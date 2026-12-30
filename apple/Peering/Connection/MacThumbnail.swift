import SwiftUI

/// A paired host as the small computer it is, showing its own wallpaper. Its state is carried by the machine itself: lit with
/// an accent light while open, a green one while reachable, and dimmed to grey while it is not.
struct MacThumbnail: View {
    enum Status { case connected, online, offline }

    let hostID: String
    let status: Status
    var frame = ComputerFrame.macBook
    /// A MacBook's screen width; everything else is drawn in proportion to it.
    var displayWidth: CGFloat = 46
    /// Off where the surface around it already says whether the Mac is up.
    var showsDot = true
    /// Told where the little screen is, for the Mac to travel from there.
    var onScreenFrame: ((CGRect) -> Void)?
    @State private var wallpaper: CGImage?

    var body: some View { AnyView(content) }

    private var content: some View {
        Group {
            if frame == .macBook { macBook } else { otherComputer }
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
        .task(id: WallpaperErasures.shared.taskID(for: hostID)) {
            let image = await WallpaperStore.thumbnail(hostID: hostID, maxPixels: max(240, Int(displayWidth * 3)))
            withAnimation(.easeOut(duration: 0.2)) { wallpaper = image }
            await WallpaperStore.prepareAhead(hostID: hostID)
        }
        .accessibilityHidden(true)
    }

    private var otherComputer: some View {
        let layout = ComputerPictureMetrics.layout(of: frame, displayWidth: displayWidth)
        return ComputerDrawing(frame: frame, width: layout.size.width) { screen }
            .saturation(status == .offline ? 0 : 1)
            .opacity(status == .offline ? 0.45 : 1)
            .overlay(alignment: .topLeading) {
                Color.clear
                    .frame(width: layout.focus.width, height: layout.focus.height)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onScreenFrame?($0) }
                    .offset(x: layout.focus.minX, y: layout.focus.minY)
            }
    }

    /// The proportions of ``MacStageMetrics`` and fills only: ``MacDrawing``'s stroked lid, copied inside a list row's
    /// button, was in every crash of a broken incremental build, and fills cost nothing to keep.
    private var macBook: some View {
        let width = displayWidth
        let height = width / MacStageMetrics.aspect
        let bezel = max(1, width * MacStageMetrics.bezel)
        let lidWidth = width + bezel * 2
        let corner = lidWidth * MacStageMetrics.lidCorner
        let rim = max(0.5, width * 0.005)
        return VStack(spacing: 0) {
            screen
                .saturation(status == .offline ? 0 : 1)
                .opacity(status == .offline ? 0.45 : 1)
                .frame(width: width, height: height)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onScreenFrame?($0) }
                .clipShape(RoundedRectangle(cornerRadius: corner - bezel, style: .continuous))
                .overlay(alignment: .top) { notch(width: width, height: height) }
                .padding(bezel)
                .background(MacStageMetrics.lid, in: lid(corner: corner))
                // The rim is a second, lighter lid showing around the first.
                .padding(rim)
                .background(PhoneStageMetrics.rim, in: lid(corner: corner + rim))
            base(width: (lidWidth + rim * 2) * MacStageMetrics.baseOverhang, height: max(2, lidWidth * MacStageMetrics.baseHeight))
        }
    }

    private func lid(corner: CGFloat) -> UnevenRoundedRectangle {
        let lower = corner * MacStageMetrics.lidLowerCorner / MacStageMetrics.lidCorner
        return UnevenRoundedRectangle(topLeadingRadius: corner, bottomLeadingRadius: lower, bottomTrailingRadius: lower, topTrailingRadius: corner, style: .continuous)
    }

    private func notch(width: CGFloat, height: CGFloat) -> some View {
        let radius = height * MacStageMetrics.notchCorner
        return UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
            .fill(.black)
            .frame(width: width * MacStageMetrics.notchWidth, height: height * MacStageMetrics.notchHeight)
    }

    private func base(width: CGFloat, height: CGFloat) -> some View {
        let radius = height * MacStageMetrics.baseCorner
        return UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
            .fill(LinearGradient(colors: [MacStageMetrics.baseTop, MacStageMetrics.baseBottom], startPoint: .top, endPoint: .bottom))
            .frame(width: width, height: height)
            .overlay(alignment: .top) {
                Rectangle().fill(MacStageMetrics.hinge).frame(height: 1)
            }
            .overlay(alignment: .top) {
                UnevenRoundedRectangle(bottomLeadingRadius: height, bottomTrailingRadius: height, style: .continuous)
                    .fill(MacStageMetrics.scoop)
                    .frame(width: width * MacStageMetrics.scoopWidth, height: height * MacStageMetrics.scoopHeight)
            }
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
