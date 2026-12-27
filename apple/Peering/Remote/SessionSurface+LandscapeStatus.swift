import PeeringKit
import SwiftUI

extension SessionSurface {
    /// What the card is as tall as before its rows have been measured.
    private static let landscapeCardEstimate: CGFloat = 340

    /// The avatar capsule that grows into the status card. One piece of glass changes size and corner as the card opens, so it reads as the capsule opening rather than a second panel arriving. The capsule keeps its place in the column, so the apps under it do not move.
    func landscapeStatusBar(availableSize: CGSize) -> some View {
        let expanded = statusBarExpanded
        let capsuleWidth = RailMetrics.roomy.width
        let room = availableSize.height - ChromeMetrics.edgeInset * 2
        let cardHeight = min(max(statusCardContentHeight, Self.landscapeCardEstimate), room)
        let size = expanded
            ? CGSize(width: expandedPanelWidth(availableWidth: availableSize.width) ?? Self.landscapeCardWidth, height: cardHeight)
            : CGSize(width: capsuleWidth, height: max(landscapeStatusHeight, 1))
        let shape = RoundedRectangle(cornerRadius: expanded ? ChromeMetrics.pillExpandedRadius : RailMetrics.roomy.cornerRadius, style: .continuous)

        return verticalStatusPill
            .opacity(expanded ? 0 : 1)
            .allowsHitTesting(!expanded)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { landscapeStatusHeight = $0 }
            .reportChromeFrame(.statusBar, into: $chromeFrames)
            .background(alignment: .topLeading) {
                Color.clear
                    .frame(width: size.width, height: size.height)
                    .glassSurface(in: shape)
            }
            .overlay(alignment: .topLeading) {
                if expanded {
                    landscapeStatusCard(availableSize: availableSize)
                        .frame(width: size.width, height: size.height, alignment: .topLeading)
                        .clipShape(shape)
                        .reportChromeFrame(.statusCard, into: $chromeFrames)
                        .transition(Self.pillContents)
                }
            }
            .chromeFramePresence(.statusCard, into: $chromeFrames, when: expanded)
            .animation(Motion.morph, value: expanded)
            .animation(Motion.settle, value: canReturnToMosaic)
            .animation(Motion.settle, value: statusCardContentHeight)
    }

    /// Fills the capsule's width less the same margin the rail buttons keep, so the gap round the avatar is the one round every other control.
    private var avatarSize: CGFloat { RailMetrics.roomy.width - ChromeMetrics.railSidePadding * 2 }

    private var verticalStatusPill: some View {
        VStack(spacing: 2) {
            Button { expandStatusBar(autoCollapses: false) } label: {
                MacAvatar(
                    wallpaper: model.currentHostID.flatMap(WallpaperStore.cached(hostID:)),
                    stateTint: connectionDotTint,
                    size: avatarSize,
                    cornerRadius: RailMetrics.roomy.cornerRadius - ChromeMetrics.railSidePadding
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(RailButtonStyle(scale: 0.92))
            .accessibilityLabel(model.shownHostName ?? "Mac")
            .accessibilityValue(connectionDotLabel)
            .accessibilityHint("Shows the connection")

            lockButton(framed: false)
            searchButton
            mosaicButton(framed: false)
            closeMosaicButton(framed: false)
            terminalButton(framed: false)
        }
        .padding(.vertical, ChromeMetrics.railPadding)
        .frame(width: RailMetrics.roomy.width)
    }

    /// In the portrait bar's order, after the lock: the capsule is that bar stood on end, and what it holds is reached without opening anything.
    private var searchButton: some View {
        sessionDot(
            symbol: "magnifyingglass",
            label: String(localized: "Search"),
            caption: String(localized: "Search"),
            framed: false,
            action: openSpotlight
        )
    }

    /// Scrolls inside the glass: the card is taller than a phone held sideways, and a glass that scrolled with its rows would leave them on nothing.
    private func landscapeStatusCard(availableSize: CGSize) -> some View {
        ScrollView(.vertical) {
            expandedStatusContent(availableWidth: availableSize.width)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { statusCardContentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
