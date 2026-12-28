import CoreGraphics
import RemoteCore

/// Slides a picture larger than the screen so a pointer steered from the phone stays in view. It moves only once the pointer nears an edge, since holding the pointer centred moved the picture on every stroke.
public struct PointerFollow {
    /// How close to an edge of the visible area, as a share of its size, the pointer may come before the picture follows it.
    static let edgeShare: CGFloat = 0.15

    public var canvas: CGSize
    public var pixelSize: CGSize?
    public var baseScale: CGFloat
    /// The part of the canvas nothing covers.
    public var visible: CGRect

    public init(canvas: CGSize, pixelSize: CGSize?, baseScale: CGFloat, visible: CGRect) {
        self.canvas = canvas
        self.pixelSize = pixelSize
        self.baseScale = baseScale
        self.visible = visible
    }

    /// How far to pan from `viewport` to keep `pointer` in view.
    public func travel(showing pointer: NormalizedPoint, at viewport: PictureViewport) -> CGSize {
        let fitted = CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize)
        let scale = baseScale * viewport.zoom
        guard fitted.width > 0, fitted.height > 0, scale > 0, visible.width > 0, visible.height > 0 else { return .zero }

        func travel(at point: CGFloat, picture: ClosedRange<CGFloat>, centre: CGFloat, visible: ClosedRange<CGFloat>, pan: CGFloat) -> CGFloat {
            func drawn(_ value: CGFloat) -> CGFloat { centre + (value - centre) * scale + pan }
            let low = drawn(picture.lowerBound)
            let high = drawn(picture.upperBound)
            let span = visible.upperBound - visible.lowerBound
            let margin = span * Self.edgeShare
            let at = drawn(point)
            // Capped by what is still hidden on that side, so the picture's edge never comes inside the screen.
            // That cap is the only test of whether there is anywhere to go: a picture shorter than the screen can still be left partly off it by a pinch or a drag, and asked to be taller first, it never followed upright.
            if at < visible.lowerBound + margin { return min(visible.lowerBound + margin - at, max(0, visible.lowerBound - low)) }
            if at > visible.upperBound - margin { return -min(at - (visible.upperBound - margin), max(0, high - visible.upperBound)) }
            return 0
        }

        return CGSize(
            width: travel(
                at: fitted.minX + CGFloat(pointer.x) * fitted.width, picture: fitted.minX...fitted.maxX,
                centre: canvas.width / 2, visible: visible.minX...visible.maxX, pan: viewport.pan.width
            ),
            height: travel(
                at: fitted.minY + CGFloat(pointer.y) * fitted.height, picture: fitted.minY...fitted.maxY,
                centre: canvas.height / 2, visible: visible.minY...visible.maxY, pan: viewport.pan.height
            )
        )
    }
}
