import PeeringKit
import SwiftUI

extension SessionSurface {
    private static let panSettleDuration: Double = 0.28
    private static let panSettleSteps = 17

    /// Eases the picture back inside its allowed range after a pinch.
    func settlePanIntoRange() {
        animatePan(to: clampedPan(pan))
    }

    /// A fitted picture moves up into the space above the keyboard bar while the keyboard sheet is open, and back when it closes.
    func liftPictureForKeyboard(_ keyboardShown: Bool) {
        guard keyboardShown else {
            if pan.height < 0, pan.width == 0 { animatePan(to: .zero) }
            return
        }
        let lift = CanvasViewport.keyboardLift(
            canvas: canvasSize,
            pixelSize: model.capturePixelSize,
            effectiveZoom: effectiveZoom,
            topInset: SceneInsets.shared.top,
            visibleBottom: keyboardBarTop
        )
        guard lift > 0 else { return }
        animatePan(to: CGSize(width: 0, height: -lift))
    }

    /// Stepped by hand because the picture is placed by a layer transform, which `withAnimation` does not reach.
    private func animatePan(to end: CGSize) {
        let start = pan
        guard start != end else { return }
        Task { @MainActor in
            for step in 1...Self.panSettleSteps {
                try? await Task.sleep(for: .seconds(Self.panSettleDuration / Double(Self.panSettleSteps)))
                // A new pinch owns the picture again.
                guard !isPinchingPicture else { return }
                let eased = 1 - pow(1 - Double(step) / Double(Self.panSettleSteps), 3)
                pan = CGSize(
                    width: start.width + (end.width - start.width) * eased,
                    height: start.height + (end.height - start.height) * eased
                )
            }
        }
    }
}
