import PeeringKit
import SwiftUI

extension SessionSurface {
    private static let panSettleDuration: Double = 0.28
    /// What a panel covering the picture leaves between its edge and the picture's.
    static let pictureRestGap: CGFloat = 8

    /// Eases the picture back inside its allowed range after a pinch.
    func settlePanIntoRange() {
        var target = clampedPan(pan)
        // Fitted again, the picture rests where the keyboard or the trackpad sheet leaves it, not in the middle of the screen behind them.
        if caretFollow == nil, let lift = coveredPictureLift() { target.height = -lift }
        animateViewport(to: PictureViewport(zoom: zoom, pan: target))
    }

    /// Where a fitted picture rests: the middle of the screen, or above whatever covers the bottom of it.
    var fittedRestPan: CGSize {
        CGSize(width: 0, height: -(coveredPictureLift() ?? 0))
    }

    /// Where something other than the picture starts at the bottom of the screen: an open sheet, or the keyboard bar.
    private var coverTop: CGFloat? {
        let top = coveringPanelTop ?? (showsKeyboardBar ? keyboardBarTop : nil)
        return top.flatMap { $0 > 0 ? $0 : nil }
    }

    /// How far a picture fitted at `zoom` goes up to clear whatever covers the bottom of the screen, or nil when nothing does or it is zoomed in.
    func coveredPictureLift(atZoom requestedZoom: CGFloat? = nil) -> CGFloat? {
        let effective = pictureBaseScale * (requestedZoom ?? zoom)
        guard effective <= 1.01, let coverTop else { return nil }
        return CanvasViewport.keyboardLift(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            effectiveZoom: effective,
            topInset: SceneInsets.shared.top,
            visibleBottom: coverTop,
            restingGap: coveringPanelTop == nil ? nil : Self.pictureRestGap
        )
    }

    /// Where an open sheet starts.
    var coveringPanelTop: CGFloat? {
        guard openPanel != nil else { return nil }
        return chromeFrames[.panel]?.minY
    }

    /// Puts the picture where the keyboard or an open sheet leaves room for it, and back when nothing covers it.
    ///
    /// Read from what is on screen now and from where a running move is headed, never from what an earlier call did:
    /// a fitted picture is placed outright, so it is right after a new source has reset the pan, and a call that lands
    /// in the middle of a zoom or recentre takes over that move with its zoom kept, instead of cutting it off halfway.
    /// Only a zoomed picture is moved relative to where it is, and remembers by how much.
    func restPictureAboveCover() {
        // Following the caret places the picture itself, and puts it back when the keyboard closes.
        guard caretFollow == nil, !isPinchingPicture else { return }
        let heading = viewportGoal ?? PictureViewport(zoom: zoom, pan: pan)
        guard pictureBaseScale * heading.zoom > 1.01 else {
            keyboardLiftApplied = 0
            let end = CGSize(width: heading.pan.width, height: -(coveredPictureLift(atZoom: heading.zoom) ?? 0))
            moveToRest(PictureViewport(zoom: heading.zoom, pan: end))
            return
        }
        let unliftedY = heading.pan.height + keyboardLiftApplied
        guard let coverTop else {
            guard keyboardLiftApplied > 0 else { return }
            keyboardLiftApplied = 0
            moveToRest(PictureViewport(zoom: heading.zoom, pan: clampedPan(CGSize(width: heading.pan.width, height: unliftedY))))
            return
        }
        let lift = CanvasViewport.zoomedKeyboardLift(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            effectiveZoom: pictureBaseScale * heading.zoom,
            panY: unliftedY,
            visibleBottom: coverTop
        )
        keyboardLiftApplied = lift
        moveToRest(PictureViewport(zoom: heading.zoom, pan: CGSize(width: heading.pan.width, height: unliftedY - lift)))
    }

    /// A move in progress is steered to the new end; otherwise only the pan moves, and the video layer animates it itself (see ``VideoLayerView/panFollowsKeyboard``).
    private func moveToRest(_ end: PictureViewport) {
        guard viewportGoal != nil else {
            movePanWithKeyboard(to: end.pan)
            return
        }
        animateViewport(to: end)
    }

    /// Jumps `pan` to its end; the video layer animates the move itself.
    private func movePanWithKeyboard(to end: CGSize) {
        guard pan != end else { return }
        panFollowsKeyboard = true
        pan = end
        Task { @MainActor in panFollowsKeyboard = false }
    }

    /// Stepped by hand because the picture is placed by a layer transform, which `withAnimation` does not reach.
    /// The keyboard bar reports a new top on every frame of its slide, so each call replaces the running animation;
    /// several running at once fought over `pan` and made the picture flicker.
    func animateViewport(to end: PictureViewport) {
        panAnimation?.cancel()
        let start = PictureViewport(zoom: zoom, pan: pan)
        guard start != end else {
            viewportGoal = nil
            return
        }
        viewportGoal = end
        panAnimation = Task { @MainActor in
            let began = ContinuousClock.now
            while !Task.isCancelled {
                // A new pinch owns the picture again.
                guard !isPinchingPicture else {
                    viewportGoal = nil
                    return
                }
                let elapsed = ContinuousClock.now - began
                let progress = min(1, elapsed / .seconds(Self.panSettleDuration))
                let eased = 1 - pow(1 - progress, 3)
                if start.zoom != end.zoom { zoom = start.zoom + (end.zoom - start.zoom) * eased }
                pan = CGSize(
                    width: start.pan.width + (end.pan.width - start.pan.width) * eased,
                    height: start.pan.height + (end.pan.height - start.pan.height) * eased
                )
                if progress >= 1 {
                    viewportGoal = nil
                    return
                }
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }
}
