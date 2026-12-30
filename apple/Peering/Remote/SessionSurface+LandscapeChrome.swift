import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// Held at the top left, with the right side given to the controls: a thumb on each edge reaches its own side, and the picture keeps the middle.
    @ViewBuilder
    func landscapeChrome(available: CGSize) -> some View {
        let trayApps = applicationDockItems
        // The chrome runs into the home indicator's band, which holds nothing of ours. Its height is measured here: the screen's `available` plus the bottom inset came out taller than the screen and pushed the rails off it.
        GeometryReader { chrome in
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: ChromeMetrics.panelGap) {
                        VStack(alignment: .leading, spacing: ChromeMetrics.panelGap) {
                            // Erased, as the portrait bar is: each control added to the capsule deepens the chrome's type, which the runtime demangler runs out of stack on.
                            dimmingBehind(AnyView(landscapeStatusBar(availableSize: available)
                                // Dimmed with the rest, and its taps fall through to the dim, which closes the card.
                                .opacity(dockWindowsApp == nil ? 1 : 0.4)
                                .allowsHitTesting(dockWindowsApp == nil)
                                .animation(Motion.tap, value: dockWindowsApp == nil)))
                            if !trayApps.isEmpty {
                                applicationTray(trayApps, maxHeight: trayMaxHeight(in: chrome.size.height))
                                    .reportChromeFrame(.dock, into: $chromeFrames)
                                    .tourAnchor(.screenDock)
                            }
                        }
                        // Above the tray, which the open card covers.
                        .zIndex(1)
                        .slidAside(.leading, when: railsAreAside)
                        // Drawn away is not gone: unseen buttons would still take the touch.
                        .allowsHitTesting(!railsAreAside)
                        Spacer(minLength: 0)
                        // The wheel under the rail: the rail scrolls to what does not fit, and this is the one control that must not.
                        VStack(spacing: ChromeMetrics.panelGap) {
                            ControlRail(maxHeight: landscapeRailMaxHeight(in: chrome.size.height) - Self.landscapeWheelHeight - ChromeMetrics.panelGap - edgeRailExtraInset * 2) {
                                sourcesButton
                                keysButton
                                appKeyRow(count: 3, inRail: true)
                                shortcutsButton
                                clipboardButton
                                landscapeQuickActions
                                escapeButton
                                tabButton
                                navigationButtons
                                filesButton
                            }
                            .arrowPad(arrowPad, side: .beside, press: pressArrow)
                            ScrollWheelView(
                                onNotch: wheelNotch(_:),
                                label: wheelLabel,
                                width: RailMetrics.roomy.width,
                                height: Self.landscapeWheelHeight
                            )
                            .reportChromeFrame(.wheel, into: $chromeFrames)
                            .tourAnchor(.screenScroll)
                        }
                        .reportChromeFrame(.trailingRail, into: $chromeFrames)
                        .tourAnchor(.screenRail)
                        .slidAside(.trailing, when: railsAreAside)
                        .allowsHitTesting(!railsAreAside)
                        // The corner curves away above and below as much as at the side.
                        .padding(.top, edgeRailExtraInset)
                    }
                    .padding(.leading, ChromeMetrics.edgeInset)
                    // On the row: a negative padding on the rail alone stops at the rail's own width, short of the edge.
                    .padding(.trailing, landscapeSideInsets.trailingRailPadding - landscapeSideInsets.trailingRailOutset)
                    .padding(.top, ChromeMetrics.edgeInset)

                    Spacer(minLength: 0)
                }
                // Over the sheet below, so the open card's dim reaches it.
                .zIndex(1)

                // After the rails at their level: over the dim that hangs behind the tray, with the tip on the tray's edge.
                railWindowsCard(trayApps, in: chrome)
                    .zIndex(1)

                if hasSeveralMacs, statusBarExpanded {
                    SessionTabs(chromeFrames: $chromeFrames)
                        .zIndex(2)
                }

                // The panel sits at the bottom, clear of both rails.
                ZStack(alignment: .bottom) {
                    floatingPanel(available, isLandscape: true)
                        .padding(.bottom, ChromeMetrics.edgeInset)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                // Anchored by the frame, not the spacer: a panel taller than the screen collapsed the spacer and slid this top-aligned stack up.
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        // A turn to portrait must not leave a stick behind, with the rails away for it, in the next landscape.
        .onDisappear { dragStick = nil }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            SceneInsets.shared.refreshSoon()
        }
        .chromeFramePresence(.sessionTabs, into: $chromeFrames, when: hasSeveralMacs && statusBarExpanded)
        .chromeFramePresence(.dock, into: $chromeFrames, when: !trayApps.isEmpty)
        .environment(\.railMetrics, .roomy)
        .chromeFramePresence(.wheel, into: $chromeFrames, when: true)
    }

    /// How much further than usual the trailing rail keeps from the screen's edges when it sits at one.
    private var edgeRailExtraInset: CGFloat { landscapeSideInsets.trailingRailPadding - ChromeMetrics.edgeInset }

    /// Top to bottom with the same margins as the left column: nothing is stacked under this rail now, so it takes the whole height.
    static let landscapeWheelHeight: CGFloat = 112

    private func landscapeRailMaxHeight(in availableHeight: CGFloat) -> CGFloat {
        availableHeight - ChromeMetrics.edgeInset * 2
    }

    /// What the left column has left under the avatar capsule, to the same bottom margin the right rail keeps.
    private func trayMaxHeight(in availableHeight: CGFloat) -> CGFloat {
        let used = landscapeStatusHeight + ChromeMetrics.panelGap + ChromeMetrics.edgeInset * 2
        let twoIcons = DockAppLabel.railIconSize * 2 + ChromeMetrics.buttonGap + ChromeMetrics.railPadding * 2
        return max(twoIcons, availableHeight - used)
    }
}
