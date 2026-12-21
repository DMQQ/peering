import CoreGraphics

extension CanvasViewport {
    /// How far to move a fitted picture up while the keyboard is open: it is centred in the space left between the top of the safe area and `visibleBottom`, where the keyboard bar begins, and goes to the top only when that space is too short for it.
    public static func keyboardLift(canvas: CGSize, pixelSize: CGSize?, effectiveZoom: CGFloat, topInset: CGFloat, visibleBottom: CGFloat, restingGap: CGFloat? = nil) -> CGFloat {
        guard effectiveZoom <= 1.01 else { return 0 }
        let fitted = CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize)
        let drawnHeight = fitted.height * effectiveZoom
        let drawnTop = (canvas.height - drawnHeight) / 2
        let space = visibleBottom - topInset
        // A gap rests the picture on the sheet; none centres it between the safe area and the sheet.
        let slack = space - drawnHeight - (restingGap ?? 0)
        let targetTop = slack > 0 ? topInset + (restingGap == nil ? slack / 2 : slack) : topInset
        return max(0, drawnTop - targetTop)
    }

    /// How far to move a zoomed picture up from `panY`: by as much as the keyboard covers, but never so far that its bottom edge rises above `visibleBottom`.
    public static func zoomedKeyboardLift(canvas: CGSize, pixelSize: CGSize?, effectiveZoom: CGFloat, panY: CGFloat, visibleBottom: CGFloat) -> CGFloat {
        let fitted = CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize)
        let drawnBottom = (canvas.height + fitted.height * effectiveZoom) / 2 + panY
        return max(0, min(canvas.height - visibleBottom, drawnBottom - visibleBottom))
    }
}
