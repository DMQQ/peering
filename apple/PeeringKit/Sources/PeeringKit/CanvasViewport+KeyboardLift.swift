import CoreGraphics

extension CanvasViewport {
    /// How far to move a fitted picture up while the keyboard is open: it is centred in the space left between the top of the safe area and `visibleBottom`, where the keyboard bar begins, and goes to the top only when that space is too short for it. Nothing for a picture that is zoomed in.
    public static func keyboardLift(canvas: CGSize, pixelSize: CGSize?, effectiveZoom: CGFloat, topInset: CGFloat, visibleBottom: CGFloat) -> CGFloat {
        guard effectiveZoom <= 1.01 else { return 0 }
        let fitted = CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize)
        let drawnHeight = fitted.height * effectiveZoom
        let drawnTop = (canvas.height - drawnHeight) / 2
        let space = visibleBottom - topInset
        let targetTop = space > drawnHeight ? topInset + (space - drawnHeight) / 2 : topInset
        return max(0, drawnTop - targetTop)
    }
}
