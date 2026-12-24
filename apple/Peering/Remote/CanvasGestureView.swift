import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

struct CanvasGestureView: UIViewRepresentable {
    var onTouchDown: (CGPoint) -> Void
    var onCursorMove: (CGSize) -> Void
    var onDragBegin: (CGPoint) -> Void
    /// The finger while the button is held: where it is, and how far it moved.
    var onDragMove: (CGPoint, CGSize) -> Void
    var onDragEnd: () -> Void
    var onTouchUp: (CGPoint) -> Void
    var onSecondaryClick: (CGPoint) -> Void
    var onHover: (CGPoint) -> Void = { _ in }
    var onScroll: (CGSize) -> Void
    var onZoom: (CGFloat, CGPoint) -> Void
    var onPinchEnded: () -> Void = {}
    var onPanCanvas: (CGSize) -> Void
    var onSizeChange: (CGSize) -> Void
    var isZoomed: Bool = false
    var blockedRegions: [CGRect] = []
    /// How far left of the picture area this view starts. Its touches are still reported in the picture area's coordinates.
    var originShift: CGFloat = 0
    var isMosaicShowing: Bool = false
    var onMosaicTap: (CGPoint) -> Void = { _ in }
    var onMosaicLift: (CGPoint) -> Void = { _ in }
    var onMosaicDrag: (CGPoint) -> Void = { _ in }
    var onMosaicDrop: () -> Void = {}
    var onDragStick: (CGPoint, CGPoint?) -> Void = { _, _ in }
    var onPictureTap: () -> Bool = { false }
    var onMultiFingerSwipe: (TrackpadSwipe) -> Void = { _ in }
    func makeUIView(context: Context) -> GestureSurfaceView {
        let view = GestureSurfaceView()
        view.isZoomed = isZoomed
        view.blockedRegions = blockedRegions
        view.bounds.origin.x = -originShift
        view.isMosaicShowing = isMosaicShowing
        view.handlers = .init(
            onTouchDown: onTouchDown,
            onCursorMove: onCursorMove,
            onDragBegin: onDragBegin,
            onDragMove: onDragMove,
            onDragEnd: onDragEnd,
            onTouchUp: onTouchUp,
            onSecondaryClick: onSecondaryClick,
            onHover: onHover,
            onScroll: onScroll,
            onZoom: onZoom,
            onPinchEnded: onPinchEnded,
            onPanCanvas: onPanCanvas,
            onSizeChange: onSizeChange,
            onMosaicTap: onMosaicTap,
            onMosaicLift: onMosaicLift,
            onMosaicDrag: onMosaicDrag,
            onMosaicDrop: onMosaicDrop,
            onDragStick: onDragStick,
            onPictureTap: onPictureTap,
            onMultiFingerSwipe: onMultiFingerSwipe
        )
        return view
    }

    func updateUIView(_ view: GestureSurfaceView, context: Context) {
        // The closures capture the current view state (zoom, pan, canvas size), so they are
        // replaced on every update rather than captured once in `makeUIView`.
        view.isZoomed = isZoomed
        view.blockedRegions = blockedRegions
        view.bounds.origin.x = -originShift
        view.isMosaicShowing = isMosaicShowing
        view.handlers = .init(
            onTouchDown: onTouchDown,
            onCursorMove: onCursorMove,
            onDragBegin: onDragBegin,
            onDragMove: onDragMove,
            onDragEnd: onDragEnd,
            onTouchUp: onTouchUp,
            onSecondaryClick: onSecondaryClick,
            onHover: onHover,
            onScroll: onScroll,
            onZoom: onZoom,
            onPinchEnded: onPinchEnded,
            onPanCanvas: onPanCanvas,
            onSizeChange: onSizeChange,
            onMosaicTap: onMosaicTap,
            onMosaicLift: onMosaicLift,
            onMosaicDrag: onMosaicDrag,
            onMosaicDrop: onMosaicDrop,
            onDragStick: onDragStick,
            onPictureTap: onPictureTap,
            onMultiFingerSwipe: onMultiFingerSwipe
        )
    }
}
