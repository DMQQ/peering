import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// Held at the top left, with the right side given to the controls: a thumb on each edge reaches its own side, and the picture keeps the middle.
    @ViewBuilder
    func landscapeChrome(available: CGSize) -> some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: ChromeMetrics.panelGap) {
                    VStack(alignment: .leading, spacing: ChromeMetrics.panelGap) {
                        landscapeStatusBar(availableSize: available)
                            .tourAnchor(.screenStatus)
                            .zIndex(1)
                        if applicationTrayIsOffered {
                            applicationTray(maxHeight: trayMaxHeight(in: available.height))
                                .reportChromeFrame(.dock, into: $chromeFrames)
                                .tourAnchor(.screenDock)
                        }
                    }
                    // Above the tray, which the open card covers.
                    .zIndex(1)
                    Spacer(minLength: 0)
                    if toolsFlyoutIsOpen { toolsFlyout }
                    ControlRail(maxHeight: railMaxHeight(in: available.height)) {
                        toolsButton
                        landscapeQuickActions
                        escapeButton
                        tabButton
                        navigationButtons
                    }
                    .reportChromeFrame(.trailingRail, into: $chromeFrames)
                    .tourAnchor(.screenRail)
                }
                .padding(.horizontal, ChromeMetrics.edgeInset)
                .padding(.top, ChromeMetrics.edgeInset)

                Spacer(minLength: 0)
            }

            if hasSeveralMacs, statusBarExpanded {
                SessionTabs(chromeFrames: $chromeFrames)
            }

            // The panel comes before the bottom row: below it, it pushed the pointer and keys up under the rail's buttons.
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: ChromeMetrics.panelGap) {
                    Spacer(minLength: 0)
                    if !model.showKeyboard {
                        appKeyRow(count: 3)
                            .reportChromeFrame(.pointer, into: $chromeFrames)
                            .tourAnchor(.screenPointer)
                    }
                }
                .padding(.horizontal, ChromeMetrics.edgeInset)
                .padding(.bottom, ChromeMetrics.bottomInset)

                floatingPanel(available, isLandscape: true)
                    .padding(.bottom, ChromeMetrics.bottomInset)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            // Anchored by the frame, not the spacer: a panel taller than the screen collapsed the spacer and slid this top-aligned stack up.
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .chromeFramePresence(.sessionTabs, into: $chromeFrames, when: hasSeveralMacs && statusBarExpanded)
        .chromeFramePresence(.dock, into: $chromeFrames, when: applicationTrayIsOffered)
        .environment(\.railMetrics, .roomy)
        .chromeFramePresence(.tools, into: $chromeFrames, when: toolsFlyoutIsOpen)
        .chromeFramePresence(.wheel, into: $chromeFrames, when: toolsFlyoutIsOpen)
        // A panel opens over the middle, where the flyout's columns would cover its edge.
        .onChange(of: openPanel) { _, panel in
            if panel != nil { withAnimation(Motion.settle) { toolsFlyoutIsOpen = false } }
        }
    }

    var toolsButton: some View {
        RailButton(
            icon: "slider.horizontal.3",
            label: String(localized: "Tools"),
            selected: toolsFlyoutIsOpen
        ) {
            withAnimation(Motion.settle) { toolsFlyoutIsOpen.toggle() }
        }
    }

    /// Opened from the rail's first button and drawn as the rails are, so it reads as more of the same column: the tools in two stacks and the scroll wheel.
    private var toolsFlyout: some View {
        let stackHeight = RailMetrics.roomy.buttonHeight * 3 + ChromeMetrics.buttonGap * 2 + ChromeMetrics.railPadding * 2
        return HStack(alignment: .top, spacing: ChromeMetrics.panelGap) {
            ControlRail(maxHeight: stackHeight) {
                keysButton
                shortcutsButton
                clipboardButton
            }
            ControlRail(maxHeight: stackHeight) {
                filesButton
                modeButton
                sourcesButton
            }
            ScrollWheelView(
                onNotch: wheelNotch(_:),
                label: wheelLabel,
                position: interactionMode == .observe ? zoomPosition : nil
            )
            .reportChromeFrame(.wheel, into: $chromeFrames)
        }
        .reportChromeFrame(.tools, into: $chromeFrames)
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    /// What the left column has left under the avatar capsule, to the same bottom margin the right rail keeps.
    private func trayMaxHeight(in availableHeight: CGFloat) -> CGFloat {
        let used = landscapeStatusHeight + ChromeMetrics.panelGap + ChromeMetrics.edgeInset * 2 + ChromeMetrics.bottomInset
        let twoIcons = Self.trayIconSize * 2 + ChromeMetrics.buttonGap + ChromeMetrics.railPadding * 2
        return max(twoIcons, availableHeight - used)
    }
}
