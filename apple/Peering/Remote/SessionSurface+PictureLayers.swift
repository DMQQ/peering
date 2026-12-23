import PeeringKit
import SwiftUI

extension SessionSurface {
    /// Everything drawn in the picture's own coordinates: a layer left unpadded would map touches to the wrong spot. The video takes the same insets itself.
    var pictureLayers: some View {
        ZStack {
            video
            ZStack {
                mosaicOverlay
                clientCursor
                carryingScrim
                gestures
                dragStickLayer
                if isHoldDragging || isDragLocked { holdDragPill }
                // Above the gesture surface, which otherwise takes every tap meant for the window's buttons.
                windowControls
                mosaicDismissButtons
            }
            .padding(.leading, pictureSideInsets?.leading ?? 0)
            .padding(.trailing, pictureSideInsets?.trailing ?? 0)
            .ignoresSafeArea()
        }
    }

    /// Nil where there are no landscape rails to keep clear of.
    var pictureSideInsets: (leading: CGFloat, trailing: CGFloat)? {
        guard deviceIsLandscape, !DeviceScene.isBookShaped, !isImmersive else { return nil }
        return landscapeSideInsets.around(pictureSize: model.capturePixelSize, screen: DeviceScene.window?.screen.bounds.size ?? .zero)
    }

    var landscapeSideInsets: LandscapeSideInsets {
        let safeSide = DeviceScene.trailingInset
        return LandscapeSideInsets(
            // A sideways phone reports the same inset on both sides.
            safeLeading: safeSide,
            safeTrailing: safeSide,
            housingIsTrailing: SceneInsets.shared.housingIsTrailing,
            railWidth: RailMetrics.roomy.width,
            gap: ChromeMetrics.edgeInset,
            edgeGap: ChromeMetrics.screenEdgeRailGap
        )
    }

    /// Chrome reports screen coordinates, and the canvas starts short of the screen's left edge.
    var canvasChromeFrames: [ChromeRegion: CGRect] {
        let leading = pictureSideInsets?.leading ?? 0
        return chromeFrames.mapValues { $0.offsetBy(dx: -leading, dy: 0) }
    }
}
