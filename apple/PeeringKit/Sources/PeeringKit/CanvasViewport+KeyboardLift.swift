import CoreGraphics

extension CanvasViewport {
    /// How far to move a fitted picture up while the keyboard is open: its top goes to the top of the safe area, so as much of it as possible clears the keyboard. Nothing for a picture that fills the height or is zoomed in.
    public static func keyboardLift(canvas: CGSize, pixelSize: CGSize?, effectiveZoom: CGFloat, topInset: CGFloat) -> CGFloat {
        guard effectiveZoom <= 1.01 else { return 0 }
        let fitted = CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize)
        let drawnHeight = fitted.height * effectiveZoom
        let drawnTop = (canvas.height - drawnHeight) / 2
        return max(0, drawnTop - topInset)
    }
}
