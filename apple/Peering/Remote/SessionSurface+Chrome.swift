import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    // MARK: - Controls

    var hasSeveralMacs: Bool { model.openSessions.count > 1 }

    func statusBarWidthCap(in available: CGFloat) -> CGFloat {
        let perSide = ChromeMetrics.panelWidth + ChromeMetrics.edgeInset + ChromeMetrics.panelGap
        // The foldable's one rail lives in the reserved strip beyond this width, so the bar has all of it.
        if DeviceScene.isBookShaped { return min(ChromeMetrics.statusBarMaxWidth, max(0, available - 2 * ChromeMetrics.edgeInset)) }
        return min(ChromeMetrics.statusBarMaxWidth, max(0, available - 2 * perSide))
    }

    var immersiveEscape: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Button {
                    leaveImmersive()
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(ColorPalette.ink)
                        .frame(width: 48, height: 48)
                        .glassSurface(in: Circle())
                }
                .contentShape(Rectangle())
                .buttonStyle(RailButtonStyle(scale: 0.92))
                .reportChromeFrame(.immersiveEscape, into: $chromeFrames)
                .reportsTopChrome([chromeFrames[.immersiveEscape]].compactMap { $0 })
                .accessibilityLabel("Show the controls")
            }
            Spacer(minLength: 0)
        }
        .padding(ChromeMetrics.edgeInset)
    }

    /// Regions are cleared by hand here: a reported region outlives its view, and the rails' leftovers would be dead bands across the picture. See ``chromeFramePresence(_:into:when:)``.
    func enterImmersive() {
        openPanel = nil
        chromeFrames = [:]
        withAnimation(Motion.settle) { isImmersive = true }
    }

    func leaveImmersive() {
        withAnimation(Motion.settle) { isImmersive = false }
        returnToTrackpad()
    }

    @ViewBuilder
    func sessionChrome(isLandscape: Bool, available: CGSize) -> some View {
        if isImmersive {
            immersiveEscape
        } else if isLandscape, !DeviceScene.isBookShaped {
            landscapeChrome(available: available)
        } else if isLandscape || DeviceScene.isBookShaped {
            ZStack(alignment: .top) {
                // Pinned to the top: a centred rail reaches down far enough for the pointer pad to cover its bottom button.
                // Inside the safe area: iOS reports symmetric landscape insets whichever side the sensor housing is on, so ignoring them puts buttons under it.
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: ChromeMetrics.panelGap) {
                        Spacer(minLength: 0)
                        if !DeviceScene.hasReservedStrip {
                            ControlRail(maxHeight: railMaxHeight(in: available.height)) {
                                landscapeQuickActions
                                escapeButton
                                tabButton
                                navigationButtons
                            }
                            .arrowPad(arrowPad, side: .beside, press: pressArrow)
                            .reportChromeFrame(.trailingRail, into: $chromeFrames)
                        }
                    }
                    .padding(.horizontal, ChromeMetrics.edgeInset)
                    .padding(.top, ChromeMetrics.edgeInset)

                    Spacer(minLength: 0)
                }

                // Capped at the space between the rails: the pill hugs a window title, which can be 74 characters, and grew over both rails. See ``SessionSurface/statusBarWidthCap(in:)``.
                dimmingBehind(statusBar(availableWidth: available.width)
                    .frame(maxWidth: statusBarWidthCap(in: available.width))
                    .frame(maxWidth: .infinity, alignment: DeviceScene.isBookShaped ? .leading : .center)
                    .padding(.leading, DeviceScene.isBookShaped ? ChromeMetrics.edgeInset : 0))
                if hasSeveralMacs, statusBarExpanded {
                    SessionTabs(chromeFrames: $chromeFrames)
                        .zIndex(2)
                }

                // The panel comes before the bottom row: below it, it pushed the pointer and keys up under the rail's buttons.
                ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: ChromeMetrics.panelGap) {
                        ScrollWheelView(
                            onNotch: wheelNotch(_:),
                            label: wheelLabel
                        )
                            .reportChromeFrame(.wheel, into: $chromeFrames)
                            .tourAnchor(.screenScroll)
                        Spacer(minLength: 0)
                        if !model.showKeyboard {
                            appKeyRow(count: 3)
                                .reportChromeFrame(.pointer, into: $chromeFrames)
                        }
                    }
                    .padding(.horizontal, ChromeMetrics.edgeInset)
                    .padding(.bottom, ChromeMetrics.bottomInset)

                    floatingPanel(available, isLandscape: true)
                        .padding(.bottom, ChromeMetrics.bottomInset)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, DeviceScene.isBookShaped ? ChromeMetrics.edgeInset : 0)
                }
                // Anchored by the frame, not the spacer: a panel taller than the screen collapsed the spacer and slid this top-aligned stack up.
                .frame(maxHeight: .infinity, alignment: .bottom)
                // The foldable's home-indicator inset is empty black under the controls; they run to the edge like the rail does.
                .ignoresSafeArea(.container, edges: DeviceScene.hasReservedStrip && !model.showKeyboard ? .bottom : [])
            }
            .overlay(alignment: .topTrailing) {
                if DeviceScene.hasReservedStrip { reservedStripRail(available: available) }
            }
            // On the stack, not the strip: a strip that went without its region taken back left a band that swallowed every touch. See ``chromeFramePresence(_:into:when:)``.
            .chromeFramePresence(
                .sessionTabs,
                into: $chromeFrames,
                when: hasSeveralMacs && statusBarExpanded
            )
        } else {
            // The pointer sits at the screen's centre, so it is drawn under the panel; as an overlay it covered any open panel's controls.
            ZStack(alignment: .bottom) {
                if !model.showKeyboard {
                    // A ZStack rather than a Group: Group has no container of its own to animate.
                    ZStack(alignment: .bottomLeading) {
                        // Reported while the wheel is away too: the walkthrough takes its targets before showing any.
                        Color.clear
                            .frame(width: ChromeMetrics.panelWidth, height: ChromeMetrics.wheelHeight)
                            .tourAnchor(.screenScroll)
                            .allowsHitTesting(false)
                        if showsPortraitWheel {
                            ScrollWheelView(
                                onNotch: { wheelNotch($0); stickClicks += 1 },
                                label: wheelLabel
                            )
                                .reportChromeFrame(.wheel, into: $chromeFrames)
                                .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(Motion.settle, value: showsPortraitWheel)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, ChromeMetrics.edgeInset)
                    .padding(.bottom, portraitWheelInset)
                }

                // Under the dock, so another icon can still be held, and over the picture, so a tap there only closes the card.
                if dockWindowsApp != nil {
                    Color.black.opacity(0.5)
                        .ignoresSafeArea()
                        .onTapGesture { dockWindowsApp = nil }
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }

                VStack(spacing: 0) {
                    dimmingBehind(statusBar(availableWidth: available.width)
                        // Dimmed with the rest, and its taps fall through to the dim, which closes the card.
                        .opacity(dockWindowsApp == nil ? 1 : 0.4)
                        .allowsHitTesting(dockWindowsApp == nil))
                    if hasSeveralMacs {
                        SessionTabs(chromeFrames: $chromeFrames)
                            .padding(.top, 6)
                            .zIndex(2)
                    }
                    Spacer(minLength: 0)
                    if showsPortraitDock {
                        // Partly into the home indicator's band, which holds nothing else.
                        portraitTray(available)
                            // Standing on the icons themselves, over whatever sheet is open above them.
                            .overlay(alignment: .bottom) {
                                dockWindowsCard
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.bottom, dockHeight - 4)
                            }
                            .padding(.bottom, DeviceScene.bottomInset > 0 ? -12 : ChromeMetrics.edgeInset)
                            .tourAnchor(.screenDock)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .animation(Motion.tap, value: dockWindowsApp == nil)
            // Everything that could follow the keyboard hides while it is up: laid out above it, the dock came back in that raised spot and dropped down from the top.
            .ignoresSafeArea(.keyboard, edges: .bottom)
            // The wheel goes with the keyboard, and a removed view leaves its region behind.
            .chromeFramePresence(.wheel, into: $chromeFrames, when: !model.showKeyboard && showsPortraitWheel)
            .chromeFramePresence(.sessionTabs, into: $chromeFrames, when: hasSeveralMacs)
        }
    }
}
