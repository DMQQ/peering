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
        insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.06)),
        removal: .identity
    )

    /// Portrait opens nearly to the glass: tied to the closed bar's measured width it came out short whenever the names were short.
    /// Not edge to edge: the display's round corners would cut a flush panel.
    /// Landscape keeps the closed bar's width: the panel shares the screen with the rails.
    /// Nil until the closed bar has been measured once.
    func expandedPanelWidth(availableWidth: CGFloat) -> CGFloat? {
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

    func statusPill(availableWidth: CGFloat) -> some View {
        // A `ZStack`, not a `Group`: a `Group` is transparent, so glass, clip and corner were a shape per state and flipping the branch cross-faded two shapes instead of growing one. Top-aligned because both states are briefly present and the pill should only grow downwards.
        ZStack(alignment: .top) {
            if statusBarExpanded {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        // Green once the session is up, not merely connected; the same dot as the closed pill's.
                        StatusDot(tint: isReconnectingToMac ? ColorPalette.caution : (model.phase == .ready ? Color.green : ColorPalette.ink))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(model.shownHostName ?? "Mac")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            if let screen = model.activeSourceTitle {
                                Text(screen)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 8)
                    }

                    Controls.divider

                    panelInfoTiles

                    Controls.divider

                    // Erased as a crash fix: the panel's mangled type grew too deep, and demangling it overflowed the main thread's stack (SIGSEGV in `decodeMangledType` under `soundButton`).
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        AnyView(panelTiles)
                    }

                    Controls.divider

                    // A hold, not a tap or a slide: a stray thumb lands on the pill, and the pill's own drag took a slider's.
                    HoldToDisconnectButton { model.disconnect() }
                }
                // Wider on the right: a control flush against the glass reads as clipped, a label is fine at the edge.
                .padding(.leading, 16)
                .padding(.trailing, 20)
                .padding(.vertical, 14)
                // Fixed rather than a floor: a panel that could grow would leave narrower rows ending short of the glass.
                .frame(width: expandedPanelWidth(availableWidth: availableWidth), alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { collapseStatusBar() }
                // Opacity only, on its own clock: a scale made the two states cross-fade as if unrelated, and the pill shape carries the movement.
                .transition(Self.pillContents)
            } else {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                            // The pill's whole report on whether the session is working.
                            // Green when connected and sending, red when connected and stopped.
                            // Green because the host picker already spends green on "this Mac is reachable".
                            // No latency figure: a number here reads as a warning even at 90 ms and frightens people into closing a session.
                            StatusDot(tint: connectionDotTint)
                                .accessibilityLabel(connectionDotLabel)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.shownHostName ?? "Mac")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)

                        HStack(spacing: 6) {
                            // A Mac being put back has no source to name; leaving the last window's title up described a session no longer there.
                            if isReconnectingToMac {
                                Text("Reconnecting…")
                                    .font(.caption2)
                                    .foregroundStyle(ColorPalette.caution)
                                    .lineLimit(1)
                            } else if let slowLabel = slowConnectionLabel {
                                Text(slowLabel)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(ColorPalette.caution)
                                    .lineLimit(1)
                            } else if let sourceTitle = model.activeSourceTitle {
                                Text(sourceTitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    // The name yields and the control does not: a window's title is unbounded, and laid out as equals it squeezed the way back out of the mosaic to nothing.
                                    .layoutPriority(0)
                            }
                            connectionPathChip
                            statsReadout
                        }
                        }
                    }

                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.leading, 16)
                .padding(.trailing, 20)
                .padding(.vertical, 8)
                // A fixed size: a pill that resized itself to the window's title would move the picture under a finger aiming at it, and a short title made it a small button.
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 56)
                .contentShape(pillShape)
                .onTapGesture { expandStatusBar() }
                .transition(Self.pillContents)
            }
        }
        // Clipped to the shape, not the bounds: `.clipped()` left contents showing outside the rounded edge. It also covers mid-flight, since content is laid out at final size from the first frame of the spring.
        .clipShape(pillShape)
        .glassSurface(in: pillShape)
    }

    /// Opt-in figures from Settings. Erased for the same reason as the pill's rows: one more view in this chain has overflowed the stack before.
    var statsReadout: AnyView {
        guard let line = SessionStatsReadout.line(
            showsPing: showsPingInPill,
            showsVideo: showsVideoStatsInPill,
            latencyMilliseconds: model.perceivedLatencyMilliseconds,
            framesPerSecond: model.videoFramesPerSecond,
            kilobitsPerSecond: model.videoKilobitsPerSecond
        ) else { return AnyView(EmptyView()) }
        return AnyView(
            Text(line)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                .layoutPriority(1)
        )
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
