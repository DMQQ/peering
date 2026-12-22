import PeeringKit
import SwiftUI

extension SessionSurface {
    private static let panSettleDuration: Double = 0.28
    /// What a panel covering the picture leaves between its edge and the picture's.
    static let pictureRestGap: CGFloat = 8

    /// Eases the picture back inside its allowed range after a pinch, and to where a sheet or the keyboard leaves it room.
    func settlePanIntoRange() {
        // The pinch scaled the pan, lift included, so the old lift is taken back before the range is applied and the cover's lift is worked out again.
        let unlifted = clampedPan(CGSize(width: pan.width, height: pan.height + keyboardLiftApplied))
        let range = PictureViewport(zoom: zoom, pan: unlifted)
        guard caretFollow == nil, coverTop != nil,
              let rest = PictureRest.place(heading: range, zoomedLift: 0, coverTop: coverTop, scene: restScene, clamp: clampedPan)
        else {
            keyboardLiftApplied = 0
            animateViewport(to: range)
            return
        }
        keyboardLiftApplied = rest.zoomedLift
        animateViewport(to: rest.viewport)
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

    /// How far a picture fitted at the given zoom goes up to clear whatever covers the bottom of the screen, or nil when nothing does or it is zoomed in.
    func coveredPictureLift(atZoom requestedZoom: CGFloat? = nil) -> CGFloat? {
        PictureRest.fittedLift(zoom: requestedZoom ?? zoom, coverTop: coverTop, scene: restScene)
    }

    private var restScene: PictureRest.Scene {
        PictureRest.Scene(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            baseScale: pictureBaseScale,
            topInset: SceneInsets.shared.top,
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
        guard let rest = PictureRest.place(
            heading: heading, zoomedLift: keyboardLiftApplied, coverTop: coverTop, scene: restScene, clamp: clampedPan
        ) else { return }
        keyboardLiftApplied = rest.zoomedLift
        moveToRest(rest.viewport)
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
