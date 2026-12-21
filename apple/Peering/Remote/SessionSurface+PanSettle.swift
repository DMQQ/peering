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

    /// How far a fitted picture goes up to clear whatever covers the bottom of the screen, or nil when nothing does or the picture is zoomed in.
    func coveredPictureLift() -> CGFloat? {
        guard effectiveZoom <= 1.01, let coverTop else { return nil }
        return CanvasViewport.keyboardLift(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            effectiveZoom: effectiveZoom,
            topInset: SceneInsets.shared.top,
            visibleBottom: coverTop,
            restingGap: coveringPanelTop == nil ? nil : Self.pictureRestGap
        )
    }

    /// Where an open sheet starts. The sources list is the one that does not lift the picture: it is a place to choose another one.
    var coveringPanelTop: CGFloat? {
        guard let panel = openPanel, panel != .sources else { return nil }
        return chromeFrames[.panel]?.minY
    }

    /// Puts the picture where the keyboard or an open sheet leaves room for it, and back when nothing covers it.
    /// A fitted picture is placed outright, from what is on screen now, so it is right after anything else has moved it:
    /// a new source resets the pan, and a lift remembered from before then pushed the next one too far.
    /// Only a zoomed picture is moved relative to where it is, and remembers by how much.
    func restPictureAboveCover() {
        // Following the caret places the picture itself, and puts it back when the keyboard closes.
        guard caretFollow == nil, !isPinchingPicture else { return }
        guard effectiveZoom > 1.01 else {
            keyboardLiftApplied = 0
            movePanWithKeyboard(to: CGSize(width: pan.width, height: fittedRestPan.height))
            return
        }
        let unliftedY = pan.height + keyboardLiftApplied
        guard let coverTop else {
            guard keyboardLiftApplied > 0 else { return }
            keyboardLiftApplied = 0
            movePanWithKeyboard(to: clampedPan(CGSize(width: pan.width, height: unliftedY)))
            return
        }
        let lift = CanvasViewport.zoomedKeyboardLift(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            effectiveZoom: effectiveZoom,
            panY: unliftedY,
            visibleBottom: coverTop
        )
        keyboardLiftApplied = lift
        movePanWithKeyboard(to: CGSize(width: pan.width, height: unliftedY - lift))
    }

    /// Jumps `pan` to its end; the video layer animates the move itself (see ``VideoLayerView/panFollowsKeyboard``).
    private func movePanWithKeyboard(to end: CGSize) {
        panAnimation?.cancel()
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
        guard start != end else { return }
        panAnimation = Task { @MainActor in
            let began = ContinuousClock.now
            while !Task.isCancelled {
                // A new pinch owns the picture again.
                guard !isPinchingPicture else { return }
                let elapsed = ContinuousClock.now - began
                let progress = min(1, elapsed / .seconds(Self.panSettleDuration))
                let eased = 1 - pow(1 - progress, 3)
                if start.zoom != end.zoom { zoom = start.zoom + (end.zoom - start.zoom) * eased }
                pan = CGSize(
                    width: start.pan.width + (end.pan.width - start.pan.width) * eased,
                    height: start.pan.height + (end.pan.height - start.pan.height) * eased
                )
                if progress >= 1 { return }
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }
}
