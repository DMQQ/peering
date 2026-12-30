import PeeringKit
import SwiftUI

extension SessionSurface {
    private var showsZoomPill: Bool {
        pictureViewport.isZoomedIn && !model.isShowingMosaic && (openPanel == nil || openPanel == .trackpad) && !statusBarExpanded && !isHoldDragging
    }

    /// Just above the keyboard while typing, where the thumb is; otherwise top centre, under the status bar where one runs along the top.
    var zoomPillLayer: some View {
        let insets = pictureSideInsets
        let statusBottom = deviceIsLandscape ? nil : chromeFrames[.statusBar]?.maxY
        let aboveKeyboard = showsKeyboardBar && restingKeyboardBarTop > 0
        return ZStack {
            if showsZoomPill {
                FollowsPicture { zoomPill }
                    .padding(.top, aboveKeyboard ? 0 : (statusBottom ?? SceneInsets.shared.top) + ChromeMetrics.edgeInset)
                    .padding(.bottom, aboveKeyboard ? canvasSize.height - restingKeyboardBarTop + ChromeMetrics.edgeInset : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: aboveKeyboard ? .bottom : .top)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .padding(.leading, insets?.leading ?? 0)
        .padding(.trailing, insets?.trailing ?? 0)
        .ignoresSafeArea()
        .animation(Motion.tap, value: showsZoomPill)
        .chromeFramePresence(.zoomPill, into: $chromeFrames, when: showsZoomPill)
    }

    private var zoomPill: some View {
        Button { resetPicture() } label: {
            Label(Double(zoom).formatted(.percent.precision(.fractionLength(0))), systemImage: "arrow.counterclockwise")
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(ColorPalette.ink)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .glassSurface(in: Capsule(), interactive: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.95))
        .reportChromeFrame(.zoomPill, into: $chromeFrames)
        .accessibilityLabel(String(localized: "Reset zoom"))
        .accessibilityValue(Double(zoom).formatted(.percent.precision(.fractionLength(0))))
    }
}
