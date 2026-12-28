import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    // MARK: - Status

    /// A `RoundedRectangle` not a `Capsule`: the corner radius carries the animation, and shape and clip read one property so glass and content agree about the edge.
    var pillShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: statusBarExpanded
                ? ChromeMetrics.pillExpandedRadius
                : ChromeMetrics.pillCollapsedRadius,
            style: .continuous
        )
    }

    /// Delayed on the way in, so the contents land into a shape that has already started to open.
    /// Leaving is not animated: a view being removed stays in its parent's layout for its removal transition, so the pill would sit at its open size through the fade. The clip closes over the content instead.
    static let pillContents = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.10)),
        removal: .identity
    )

    /// The closed bar's own exit: it is the smaller of the two, so fading it out cannot hold the pill at the wrong size, and it is gone before the open panel's text arrives. Cut instantly, its name and detail line still showed over the panel's own name and screen for the first frames of the spring.
    static let closedPillContents = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.06)),
        removal: .opacity.animation(.easeIn(duration: 0.08))
    )

    /// The card the landscape pill's state button opens: its closed form is a narrow column, so there is no bar width to open into.
    static let landscapeCardWidth: CGFloat = 340

    /// Portrait opens nearly to the glass: tied to the closed bar's measured width it came out short whenever the names were short.
    /// Not edge to edge: the display's round corners would cut a flush panel.
    /// Landscape keeps the closed bar's width: the panel shares the screen with the rails.
    /// Nil until the closed bar has been measured once.
    func expandedPanelWidth(availableWidth: CGFloat) -> CGFloat? {
        if deviceIsLandscape, !DeviceScene.isBookShaped { return Self.landscapeCardWidth }
        guard collapsedBarWidth > 0, availableWidth > 0 else { return nil }
        guard !deviceIsLandscape else { return collapsedBarWidth }
        return availableWidth - ChromeMetrics.edgeInset * 2
    }

    /// Erased: with the pill's rows inside, the chrome's generic type grew deep enough that resolving its metadata overflowed the main thread's stack on the first draw of a session.
    func statusBar(availableWidth: CGFloat) -> AnyView {
        AnyView(HStack(alignment: .center, spacing: 5) {
            if !statusBarExpanded {
                lockDot.layoutPriority(1)
            }
            statusPill(availableWidth: availableWidth)
            if !statusBarExpanded {
                searchDot.layoutPriority(1)
                mosaicDot.layoutPriority(1)
                closeMosaicDot.layoutPriority(1)
                terminalDot.layoutPriority(1)
            }
        }
        // The closed bar's width, taken while closed: the panel opens into this much so the pill swallows the circles' space instead of the bar shrinking.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            guard !statusBarExpanded else { return }
            collapsedBarWidth = width
        }
        // The one animation on this bar, for what the pill holds: without it the rows would jump in the frame the picture changes. Keyed on one condition so it does not fight the pill's own spring.
        .animation(Motion.settle, value: canReturnToMosaic)
        // Narrower than the rails' inset on purpose: the pill's rows need the width.
        .padding(.horizontal, 6)
        .padding(.top, ChromeMetrics.edgeInset)
        .reportChromeFrame(.statusBar, into: $chromeFrames))
    }

    /// The closed pill's second line: what is on screen, the path, and the opt-in figures. Kept whole and slid by ``Ticker`` when it is wider than the pill, where squeezing it wrapped the chip and cut the figures.
    private var pillDetailLine: some View {
        HStack(spacing: 6) {
            // A Mac being put back has no source to name; leaving the last window's title up described a session no longer there.
            if isReconnectingToMac {
                Text("Reconnecting…")
                    .font(.caption2)
                    .foregroundStyle(ColorPalette.caution)
            } else if let slowLabel = slowConnectionLabel {
                Text(slowLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(ColorPalette.caution)
            } else if let sourceTitle = model.activeSourceTitle {
                Text(sourceTitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    // A window's title is unbounded, and the figures after it should come round in a few seconds.
                    .frame(maxWidth: 220, alignment: .leading)
            }
            connectionPathChip
            statsReadout
        }
        .lineLimit(1)
    }

    /// The open card's rows, without its glass, so the landscape card can sit in one of its own.
    func expandedStatusContent(availableWidth: CGFloat) -> some View {
        statusCardLayout
            // Wider on the right: a control flush against the glass reads as clipped, a label is fine at the edge.
            .padding(.leading, 16)
            .padding(.trailing, 20)
            .padding(.vertical, 14)
            // Fixed rather than a floor: a panel that could grow would leave narrower rows ending short of the glass.
            .frame(width: expandedPanelWidth(availableWidth: availableWidth), alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { collapseStatusBar() }
            .accessibilityElement(children: .contain)
            .accessibilityAction(.escape) { collapseStatusBar() }
    }

    /// The closed pill spoken in one breath: how the connection is, what is on screen and the path.
    private var pillSpokenState: String {
        let picture = isReconnectingToMac ? nil : model.activeSourceTitle
        return [connectionDotLabel, picture, model.sessionPath?.chipTitle].compactMap(\.self).joined(separator: ", ")
    }

    func statusPill(availableWidth: CGFloat) -> some View {
        // A `ZStack`, not a `Group`: a `Group` is transparent, so glass, clip and corner were a shape per state and flipping the branch cross-faded two shapes instead of growing one. Top-aligned because both states are briefly present and the pill should only grow downwards.
        ZStack(alignment: .top) {
            if statusBarExpanded {
                expandedStatusContent(availableWidth: availableWidth)
                // Opacity only, on its own clock: a scale made the two states cross-fade as if unrelated, and the pill shape carries the movement.
                .transition(Self.pillContents)
            } else {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                            // The pill's whole report on whether the session is working.
                            // Green when connected and sending, red when connected and stopped.
                            // Green because the host picker already spends green on "this Mac is reachable".
                            // No latency figure: a number here reads as a warning even at 90 ms and frightens people into closing a session.
                            MacAvatar(
                                wallpaper: model.currentHostID.flatMap(WallpaperStore.cached(hostID:)),
                                stateTint: connectionDotTint,
                                size: 38
                            )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.shownHostName ?? "Mac")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)

                        Ticker(content: AnyView(pillDetailLine))
                        }
                    }

                    Spacer(minLength: 0)
                    // Drawn as a button, not made one: the whole pill is the target.
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(ColorPalette.ink.opacity(0.12), in: Circle())
                }
                .padding(.leading, 10)
                .padding(.trailing, 13)
                .padding(.vertical, 8)
                // A fixed size: a pill that resized itself to the window's title would move the picture under a finger aiming at it, and a short title made it a small button.
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 56)
                .contentShape(pillShape)
                .onTapGesture { expandStatusBar() }
                // Opens as the pull passes the mark, not when the finger lifts.
                .gesture(DragGesture(minimumDistance: 16).onChanged { drag in
                    if !showsSpotlight, drag.translation.height > 24, drag.translation.height > abs(drag.translation.width) { openSpotlight() }
                })
                // One button for VoiceOver, as the landscape avatar is. Opened this way the card stays: 2.5 seconds is too short to move through it.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.shownHostName ?? "Mac")
                .accessibilityValue(pillSpokenState)
                .accessibilityHint("Shows the connection")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { expandStatusBar(autoCollapses: false) }
                .transition(Self.closedPillContents)
            }
        }
        // Clipped to the shape, not the bounds: `.clipped()` left contents showing outside the rounded edge. It also covers mid-flight, since content is laid out at final size from the first frame of the spring.
        .clipShape(pillShape)
        .glassSurface(in: pillShape)
    }

    func actionChip(
        _ label: String,
        systemImage: String,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            PanelTileLabel(title: label, systemImage: systemImage)
                .foregroundStyle(tint ?? ColorPalette.ink)
                .panelTile()
        }
        .buttonStyle(RailButtonStyle(scale: 0.94))
    }
}

extension SessionSurface {
    /// Puts the open card's dim right behind it, over everything else the screen holds: a layer under the whole chrome left the dock and its sheets lit.
    func dimmingBehind(_ header: some View) -> some View {
        // Oversized, since it is only as placed as the header it hangs from.
        header
            .chromeTextSize()
            .reportsTopChrome(topChromeFrames)
            .background { expandedStatusDim.frame(width: 3000, height: 3000) }
            .zIndex(1)
    }

    /// What a notice from outside this screen (a file the Mac sent) keeps clear of: the bar and what hangs from it, and the rail that starts beside it.
    private var topChromeFrames: [CGRect] {
        [ChromeRegion.statusBar, .statusCard, .sessionTabs, .trailingRail].compactMap { chromeFrames[$0] }
    }

    private var expandedStatusDim: some View {
        Color.black
            .opacity(statusBarExpanded ? 0.5 : 0)
            .ignoresSafeArea()
            // Takes the touch as well as the light: a tap or drag beside the card closes it and reaches nothing underneath.
            .contentShape(Rectangle())
            .allowsHitTesting(statusBarExpanded)
            .onTapGesture { collapseStatusBar() }
            .gesture(DragGesture(minimumDistance: 4).onChanged { _ in collapseStatusBar() })
            .animation(Motion.settle, value: statusBarExpanded)
    }
}
