import PeeringKit
import SwiftUI

extension SessionSurface {
    /// Under the fitted picture of a portrait screen there is a black band the Mac's wide screen leaves, and the pad is drawn into it: a pointer area where the thumb already rests.
    static let trackpadBandLeastHeight: CGFloat = 110
    static let trackpadBandMostHeight: CGFloat = 230
    private static let bandGap: CGFloat = 10

    /// Where the pad goes, in the screen's own coordinates, or nil when the picture leaves too little room or something else owns the space.
    private var trackpadBandFrame: CGRect? {
        guard !deviceIsLandscape, openPanel == nil, !model.showKeyboard, !model.isShowingMosaic,
              effectiveZoom <= 1.01,
              let pixelSize = model.capturePixelSize, canvasSize.width > 0
        else { return nil }
        let picture = CanvasGeometry.videoRect(bounds: canvasSize, pixelSize: pixelSize)
        // The key row and the wheel both stand in the lower chrome: the pad stays above whichever is higher.
        let floor = [chromeFrames[.pointer]?.minY, chromeFrames[.wheel]?.minY].compactMap { $0 }.min()
        guard let floor else { return nil }
        let top = picture.maxY + Self.bandGap
        let height = min(floor - Self.bandGap - top, Self.trackpadBandMostHeight)
        guard height >= Self.trackpadBandLeastHeight else { return nil }
        return CGRect(x: ChromeMetrics.edgeInset, y: floor - Self.bandGap - height, width: canvasSize.width - ChromeMetrics.edgeInset * 2, height: height)
    }

    @ViewBuilder
    var trackpadBand: some View {
        let frame = trackpadBandFrame
        Color.clear
            .overlay(alignment: .topLeading) {
                if let frame {
                    pointerPad(height: frame.height, outlined: false)
                        .frame(width: frame.width)
                        .offset(x: frame.minX, y: frame.minY)
                        .reportChromeFrame(.trackpadBand, into: $chromeFrames)
                        .transition(.opacity)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(frame != nil)
            .chromeFramePresence(.trackpadBand, into: $chromeFrames, when: frame != nil)
            .animation(Motion.settle, value: frame != nil)
    }
}
