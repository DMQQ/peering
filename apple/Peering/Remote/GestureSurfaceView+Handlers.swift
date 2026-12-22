import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension GestureSurfaceView {
    @objc func handleOneFingerPan(_ gesture: UIPanGestureRecognizer) {
        let point = gesture.location(in: self)

        let isEnding = gesture.state == .ended
            || gesture.state == .cancelled
            || gesture.state == .failed
        if gesture.state == .began {
            ignoresCurrentGesture = CanvasGeometry.isBlocked(point, regions: blockedRegions)
            let travelled = gesture.translation(in: self)
            dragOrigin = CGPoint(x: point.x - travelled.x, y: point.y - travelled.y)
        }
        defer { if isEnding { ignoresCurrentGesture = false } }
        guard !ignoresCurrentGesture else { return }
        if !interactionMode.oneFingerDragPansCanvas { handlers?.onDragStick(dragOrigin, isEnding ? nil : point) }

        // The end is not skipped with the movement: a drag begun before the pinch has the Mac's button down, and needs its release.
        if isPinching {
            // Dropped, not saved up, or it would land in one jump when the pinch ended.
            gesture.setTranslation(.zero, in: self)
            return
        }

        let moved = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        guard moved != .zero else { return }
        let travel = CGSize(width: moved.x, height: moved.y)
        if interactionMode.oneFingerDragPansCanvas {
            handlers?.onPanCanvas(travel)
        } else {
            // A finger that is moving moves the pointer and presses nothing; the button comes down only for a held finger, see ``handleDragHold``.
            handlers?.onCursorMove(travel)
        }
    }

    /// `.failed` is not a drop: nothing was picked up.
    @objc func handleMosaicLift(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: self)
        switch gesture.state {
        case .began:
            handlers?.onMosaicLift(point)
        case .changed:
            handlers?.onMosaicDrag(point)
        case .ended, .cancelled:
            handlers?.onMosaicDrop()
        default:
            break
        }
    }

    @objc func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: self)
        // A tap on the picture closes an open panel and goes no further. The keyboard is the exception, since tapping a Mac text field is how typing starts. The expanded pill closes too, but that tap still reaches the Mac.
        guard !CanvasGeometry.isBlocked(point, regions: blockedRegions) else { return }

        if handlers?.onPictureTap() == true { return }

        // The mosaic comes before the observe-mode guard: selecting a tile asks for a source and sends no input.
        if isMosaicShowing {
            handlers?.onMosaicTap(point)
            return
        }

        guard interactionMode.tapsReachTheMac else { return }
        handlers?.onTouchDown(point)
        handlers?.onTouchUp(point)
    }

    @objc func handleDragHold(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: self)
        switch gesture.state {
        case .began:
            isHoldDragging = true
            lastDragPoint = point
            dragOrigin = point
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            handlers?.onDragBegin()
        case .changed:
            // With a second finger down the location is the pair's centre; the pinch and the scroll own that movement.
            let moved = CGSize(width: point.x - lastDragPoint.x, height: point.y - lastDragPoint.y)
            lastDragPoint = point
            handlers?.onDragStick(dragOrigin, point)
            guard gesture.numberOfTouches == 1, !isPinching, moved != .zero else { return }
            handlers?.onCursorMove(moved)
        case .ended, .cancelled, .failed:
            guard isHoldDragging else { return }
            isHoldDragging = false
            handlers?.onDragStick(dragOrigin, nil)
            handlers?.onDragEnd()
        default:
            break
        }
    }

    @objc func handleTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
        if gesture.state == .began {
            let start = gesture.location(in: self)
            ignoresTwoFingerGesture = CanvasGeometry.isBlocked(start, regions: blockedRegions)
            suppressTwoFingerPanUntilEnd = false
            twoFingerDragPansCanvas = interactionMode.twoFingerDragPansCanvas(isZoomed: isZoomed)
        }
        if gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed {
            ignoresTwoFingerGesture = false
        }
        guard !ignoresTwoFingerGesture else { return }

        let isEnding = gesture.state == .ended
            || gesture.state == .cancelled
            || gesture.state == .failed

        // During a pinch the simultaneous pan recognizer alone owns finger movement; both panning applied the centroid delta twice (a visible snap).
        if !suppressTwoFingerPanUntilEnd,
           isPinching || pinch.state == .began || pinch.state == .changed {
            let movement = gesture.translation(in: self)
            gesture.setTranslation(.zero, in: self)
            if let movement = CanvasGestureRouting.pinchPanTranslation(
                translation: movement,
                suppressingAfterPinch: false
            ) {
                handlers?.onPanCanvas(CGSize(width: movement.x, height: movement.y))
            }
            return
        }

        if !CanvasGestureRouting.shouldDeliverTwoFingerPan(
            whilePinching: isPinching,
            suppressingAfterPinch: suppressTwoFingerPanUntilEnd
        ) {
            gesture.setTranslation(.zero, in: self)
            if isEnding { suppressTwoFingerPanUntilEnd = false }
            return
        }

        let decision = CanvasGestureRouting.twoFingerPan(
            translation: gesture.translation(in: self),
            whilePinching: isPinching
        )
        if decision.resetsRecognizerTranslation {
            gesture.setTranslation(.zero, in: self)
        }
        guard let point = decision.translation else { return }
        let translation = CGSize(width: point.x, height: point.y)
        if twoFingerDragPansCanvas {
            handlers?.onPanCanvas(translation)
        } else {
            handlers?.onScroll(translation)
        }
    }

    @objc func handleTwoFingerTap(_ gesture: UITapGestureRecognizer) {
        guard interactionMode.tapsReachTheMac else { return }
        let point = gesture.location(in: self)
        guard !CanvasGeometry.isBlocked(point, regions: blockedRegions) else { return }
        handlers?.onSecondaryClick(point)
    }

    @objc func handleMultiFingerSwipe(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            // Toggling `isEnabled` cancels a recogniser, ending the Mac's held button or scroll; touches already down are not handed back.
            for recognizer in [oneFingerPan, twoFingerPan, pinch] {
                recognizer.isEnabled = false
                recognizer.isEnabled = true
            }
        case .ended:
            let travel = gesture.translation(in: self)
            guard let swipe = TrackpadSwipe(dx: travel.x, dy: travel.y) else { return }
            handlers?.onMultiFingerSwipe(swipe)
        default:
            break
        }
    }

    @objc func handleHover(_ gesture: UIHoverGestureRecognizer) {
        guard gesture.state == .began || gesture.state == .changed else { return }
        guard interactionMode.tapsReachTheMac, !isMosaicShowing else { return }
        let point = gesture.location(in: self)
        guard !CanvasGeometry.isBlocked(point, regions: blockedRegions) else { return }
        handlers?.onHover(point)
    }

    @objc func handlePointerScroll(_ gesture: UIPanGestureRecognizer) {
        if gesture.state == .began {
            pointerScrollPansCanvas = interactionMode.twoFingerDragPansCanvas(isZoomed: isZoomed)
        }
        let moved = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        guard moved != .zero else { return }
        let translation = CGSize(width: moved.x, height: moved.y)
        if pointerScrollPansCanvas {
            handlers?.onPanCanvas(translation)
        } else if interactionMode.tapsReachTheMac, !isMosaicShowing {
            handlers?.onScroll(translation)
        }
    }

    func pointerInteraction(
        _ interaction: UIPointerInteraction,
        regionFor request: UIPointerRegionRequest,
        defaultRegion: UIPointerRegion
    ) -> UIPointerRegion? {
        guard interactionMode.tapsReachTheMac, !isMosaicShowing,
              !CanvasGeometry.isBlocked(request.location, regions: blockedRegions)
        else { return nil }
        return defaultRegion
    }

    func pointerInteraction(
        _ interaction: UIPointerInteraction,
        styleFor region: UIPointerRegion
    ) -> UIPointerStyle? {
        .hidden()
    }

    @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        // **A pinch resizes the picture, in every mode.**

        // Set before the chrome check, so a pinch begun over a panel does not scroll the Mac behind it.
        switch gesture.state {
        case .began:
            pinchIgnoresChrome = CanvasGeometry.isBlocked(
                gesture.location(in: self),
                regions: blockedRegions
            )
            isPinching = true
        case .changed:
            isPinching = true
        case .ended, .cancelled, .failed:
            isPinching = false
            suppressTwoFingerPanUntilEnd = true
            if !pinchIgnoresChrome { handlers?.onPinchEnded() }
        default:
            break
        }
        guard !pinchIgnoresChrome else { return }

        let point = gesture.location(in: self)

        let phase: CanvasGestureRouting.PinchPhase = switch gesture.state {
        case .began: .began
        case .changed: .changed
        case .ended: .ended
        case .cancelled: .cancelled
        case .failed: .failed
        default: .changed
        }
        let scale = gesture.scale
        gesture.scale = 1
        guard let appliedScale = CanvasGestureRouting.pinchScale(for: phase, scale: scale) else { return }
        handlers?.onZoom(appliedScale, point)
    }
}
