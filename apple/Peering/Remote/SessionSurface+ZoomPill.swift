import PeeringKit
import SwiftUI

extension SessionSurface {
    private var showsZoomPill: Bool {
        zoom > 1.01 && !model.isShowingMosaic && openPanel == nil && !statusBarExpanded && !isHoldDragging
    }

    /// Top centre of the picture, under the status bar where one runs along the top.
    var zoomPillLayer: some View {
        let insets = pictureSideInsets
        let statusBottom = deviceIsLandscape ? nil : chromeFrames[.statusBar]?.maxY
        return ZStack {
            if showsZoomPill {
                zoomPill
                    .padding(.top, (statusBottom ?? SceneInsets.shared.top) + ChromeMetrics.edgeInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
