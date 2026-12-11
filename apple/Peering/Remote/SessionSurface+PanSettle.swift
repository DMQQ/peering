import PeeringKit
import SwiftUI

extension SessionSurface {
    private static let panSettleDuration: Double = 0.28

    /// Eases the picture back inside its allowed range after a pinch.
    func settlePanIntoRange() {
        animatePan(to: clampedPan(pan))
    }

    /// The picture moves up into the space above the keyboard bar while the keyboard is open, and back by the same amount when it closes.
    /// `coveredFrom` is where something other than the keyboard bar starts covering the picture, such as the trackpad sheet.
    func liftPictureForKeyboard(_ keyboardShown: Bool, coveredFrom: CGFloat? = nil) {
        let visibleBottom = coveredFrom ?? keyboardBarTop
        let unliftedY = pan.height + keyboardLiftApplied
        guard keyboardShown else {
            guard keyboardLiftApplied > 0 else { return }
            keyboardLiftApplied = 0
            movePanWithKeyboard(to: clampedPan(CGSize(width: pan.width, height: unliftedY)))
            return
        }
        let lift: CGFloat
        if effectiveZoom <= 1.01 {
            lift = CanvasViewport.keyboardLift(
                canvas: canvasSize,
                pixelSize: model.capturePixelSize,
                effectiveZoom: effectiveZoom,
                topInset: SceneInsets.shared.top,
                visibleBottom: visibleBottom
            )
        } else {
            lift = CanvasViewport.zoomedKeyboardLift(
                canvas: canvasSize,
                pixelSize: model.capturePixelSize,
                effectiveZoom: effectiveZoom,
                panY: unliftedY,
                visibleBottom: visibleBottom
            )
        }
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
    private func animatePan(to end: CGSize) {
        panAnimation?.cancel()
        let start = pan
        guard start != end else { return }
        panAnimation = Task { @MainActor in
            let began = ContinuousClock.now
            while !Task.isCancelled {
                // A new pinch owns the picture again.
                guard !isPinchingPicture else { return }
                let elapsed = ContinuousClock.now - began
                let progress = min(1, elapsed / .seconds(Self.panSettleDuration))
                let eased = 1 - pow(1 - progress, 3)
                pan = CGSize(
                    width: start.width + (end.width - start.width) * eased,
                    height: start.height + (end.height - start.height) * eased
                )
                if progress >= 1 { return }
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }
}
