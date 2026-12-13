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
    }

    @ViewBuilder
    func sessionChrome(isLandscape: Bool, available: CGSize) -> some View {
        if isImmersive {
            immersiveEscape
        } else if isLandscape || DeviceScene.isBookShaped {
            ZStack(alignment: .top) {
                // Pinned to the top: a centred rail reaches down far enough for the pointer pad to cover its bottom button.
                // Inside the safe area: iOS reports symmetric landscape insets whichever side the sensor housing is on, so ignoring them puts buttons under it.
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: ChromeMetrics.panelGap) {
                        if !DeviceScene.isBookShaped {
                            ControlRail(maxHeight: railMaxHeight(in: available.height)) {
                                keysButton
                                shortcutsButton
                                clipboardButton
                                filesButton
                                modeButton
                                sourcesButton
                                settingsButton
                            }
                            .reportChromeFrame(.leadingRail, into: $chromeFrames)
                            .tourAnchor(.screenRail)
                        }
                        Spacer(minLength: 0)
                        if !DeviceScene.hasReservedStrip {
                            ControlRail(maxHeight: railMaxHeight(in: available.height)) {
                                landscapeQuickActions
                                escapeButton
                                tabButton
                                navigationButtons
                            }
                            .reportChromeFrame(.trailingRail, into: $chromeFrames)
                        }
                    }
                    .padding(.horizontal, ChromeMetrics.edgeInset)
                    .padding(.top, ChromeMetrics.edgeInset)

                    Spacer(minLength: 0)
                }

                // Capped at the space between the rails: the pill hugs a window title, which can be 74 characters, and grew over both rails. See ``SessionSurface/statusBarWidthCap(in:)``.
                statusBar(availableWidth: available.width)
                    .frame(maxWidth: statusBarWidthCap(in: available.width))
                    .frame(maxWidth: .infinity, alignment: DeviceScene.isBookShaped ? .leading : .center)
                    .padding(.leading, DeviceScene.isBookShaped ? ChromeMetrics.edgeInset : 0)
                    .tourAnchor(.screenStatus)
                if hasSeveralMacs, statusBarExpanded {
                    SessionTabs(chromeFrames: $chromeFrames)
                }

                // The panel comes before the bottom row: below it, it pushed the pointer and keys up under the rail's buttons.
                ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: ChromeMetrics.panelGap) {
                        ScrollWheelView(
                            onNotch: wheelNotch(_:),
                            label: wheelLabel,
                            position: interactionMode == .observe ? zoomPosition : nil
                        )
                            .reportChromeFrame(.wheel, into: $chromeFrames)
                        Spacer(minLength: 0)
                        if !model.showKeyboard {
                            pointerColumn
                                .reportChromeFrame(.pointer, into: $chromeFrames)
                                .tourAnchor(.screenPointer)
                                .offset(x: DeviceScene.hasReservedStrip ? 0 : joystickColumnOffset)
                        }
                    }
                    .padding(.horizontal, ChromeMetrics.edgeInset)
                    .padding(.bottom, ChromeMetrics.bottomInset)

                    floatingPanel(available, isLandscape: true)
                        .padding(.bottom, ChromeMetrics.bottomInset)
                        .frame(maxWidth: .infinity, alignment: panelAlignmentBesideRail)
                        .padding(.leading, panelLeadingGapBesideRail)
                        .padding(.trailing, DeviceScene.isBookShaped ? ChromeMetrics.edgeInset : 0)

                    applicationDock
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
            .chromeFramePresence(
                .dock,
                into: $chromeFrames,
                when: applicationDockIsOffered
            )
        } else {
            // The pointer sits at the screen's centre, so it is drawn under the panel; as an overlay it covered any open panel's controls.
            ZStack(alignment: .bottom) {
                if !model.showKeyboard {
                    portraitPointer
                        .reportChromeFrame(.pointer, into: $chromeFrames)
                        .tourAnchor(.screenPointer)
                    // On the dock, centred across: `maxHeight: .infinity` alone put the joystick mid-screen, where no thumb reaches.
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, dockHeight + ChromeMetrics.edgeInset + ChromeMetrics.panelGap)

                    // A ZStack rather than a Group: Group has no container of its own to animate.
                    ZStack(alignment: .bottomLeading) {
                        if !model.isShowingMosaic {
                            ScrollWheelView(
                                onNotch: wheelNotch(_:),
                                label: wheelLabel,
                                position: interactionMode == .observe ? zoomPosition : nil
                            )
                                .reportChromeFrame(.wheel, into: $chromeFrames)
                                .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(Motion.settle, value: model.isShowingMosaic)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, ChromeMetrics.edgeInset)
                    .padding(.bottom, dockHeight + ChromeMetrics.edgeInset + ChromeMetrics.panelGap)
                }

                VStack(spacing: 0) {
                    statusBar(availableWidth: available.width)
                        .tourAnchor(.screenStatus)
                    if hasSeveralMacs {
                        SessionTabs(chromeFrames: $chromeFrames)
                            .padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                    if !model.showKeyboard {
                        // Partly into the home indicator's band, which holds nothing else.
                        portraitTray(available)
                            .padding(.bottom, -12)
                            .tourAnchor(.screenDock)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            // Everything that could follow the keyboard hides while it is up: laid out above it, the dock came back in that raised spot and dropped down from the top.
            .ignoresSafeArea(.keyboard, edges: .bottom)
            // The wheel goes with the keyboard, and a removed view leaves its region behind.
            .chromeFramePresence(.wheel, into: $chromeFrames, when: !model.showKeyboard && !model.isShowingMosaic)
            .chromeFramePresence(.sessionTabs, into: $chromeFrames, when: hasSeveralMacs)
            .animation(Motion.settle, value: interactionMode)
        }
    }
}
