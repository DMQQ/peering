import PeeringKit
import SwiftUI

extension SessionSurface {
    /// Everything drawn in the picture's own coordinates: a layer left unpadded would map touches to the wrong spot. The video takes the same insets itself.
    var pictureLayers: some View {
        ZStack {
            FollowsPicture { video }
            #if DEBUG
            FollowsPicture { seededPicture }
            #endif
            ZStack {
                FollowsPicture { mosaicOverlay }
                FollowsPicture { clientCursor }
                FollowsPicture { carryingScrim }
                // Out to the screen's edges, so the stick can use the room the rails leave; they sit above and take their own touches.
                gestures
                    .padding(.leading, -(pictureSideInsets?.leading ?? 0))
                    .padding(.trailing, -(pictureSideInsets?.trailing ?? 0))
                dragStickLayer
                stickMouseLayer
                if isHoldDragging || isDragLocked { holdDragPill }
                // Above the gesture surface, which otherwise takes every tap meant for the window's buttons.
                FollowsPicture { windowControls }
                FollowsPicture { mosaicDismissButtons }
            }
            .padding(.leading, pictureSideInsets?.leading ?? 0)
            .padding(.trailing, pictureSideInsets?.trailing ?? 0)
            .ignoresSafeArea()
        }
    }

    /// What the walkthrough rings for the gesture steps: the middle of the picture, leaving its card somewhere to stand.
    var tourPictureSpot: some View {
        // Sized by layout alone: the tour takes the targets present on its first pass, before the window has been measured.
        Color.clear
            .frame(maxHeight: 240)
            .tourAnchor(.screenPicture)
            .padding(.horizontal, 28)
            // Upright the picture sits above centre, clear of whatever sheet is open under it.
            .padding(.bottom, deviceIsLandscape ? 0 : 240)
            .allowsHitTesting(false)
    }

    /// Where the picture and its touch layers live: the window, less what the rails take. Mapped against the whole window, the pointer was drawn and clicked a rail's width off.
    var canvasSize: CGSize {
        let insets = pictureSideInsets
        return CGSize(width: max(0, windowSize.width - (insets?.leading ?? 0) - (insets?.trailing ?? 0)), height: windowSize.height)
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
