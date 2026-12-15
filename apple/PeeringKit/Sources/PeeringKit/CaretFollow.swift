import CoreGraphics
import RemoteCore

/// Keeps the Mac's text caret readable and in view while typing. A fitted picture is zoomed in once; after that the picture moves only when the caret leaves the middle of what is visible, so it is not nudged on every keystroke.
public struct CaretFollow {
    /// One Mac point drawn this many phone points keeps 13-point form text at about 10.
    static let readableScale: CGFloat = 0.75
    /// How far into the visible area, as a share from each side, the caret may go before the picture moves to bring it back to the middle.
    static let edgeShare: CGFloat = 0.2

    public var canvas: CGSize
    public var pixelSize: CGSize?
    /// The Mac's size in points, which says how far to zoom for its text to be readable.
    public var pointSize: CGSize
    /// What the picture is scaled by under the user's zoom: above 1 when it fills the screen.
    public var baseScale: CGFloat
    /// The part of the canvas left uncovered while typing.
    public var visible: CGRect
    /// The chrome margin a pan may reach past the picture's edge.
    public var margin: CGSize

    public init(canvas: CGSize, pixelSize: CGSize?, pointSize: CGSize, baseScale: CGFloat, visible: CGRect, margin: CGSize) {
        self.canvas = canvas
        self.pixelSize = pixelSize
        self.pointSize = pointSize
        self.baseScale = baseScale
        self.visible = visible
        self.margin = margin
    }

    /// Where the picture should go to show `caret`, or nil when it already shows it.
    public func viewport(showing caret: NormalizedPoint, from current: PictureViewport) -> PictureViewport? {
        let fitted = CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize)
        guard fitted.width > 0, fitted.height > 0, baseScale > 0, visible.width > 0, visible.height > 0 else { return nil }
        let zoom = typingZoom(from: current.zoom, fittedWidth: fitted.width)
        let scale = baseScale * zoom
        let rezoomed = zoom != current.zoom
        let comfort = visible.insetBy(dx: visible.width * Self.edgeShare, dy: visible.height * Self.edgeShare)

        /// The pan on one axis: kept while the caret is inside the comfortable band, otherwise the one that puts it in the middle.
        func pan(content: CGFloat, centre: CGFloat, current: CGFloat, band: ClosedRange<CGFloat>, middle: CGFloat) -> CGFloat {
            let offset = (content - centre) * scale
            guard rezoomed || !band.contains(offset + centre + current) else { return current }
            return middle - offset - centre
        }

        let moved = CGSize(
            width: pan(
                content: fitted.minX + CGFloat(caret.x) * fitted.width, centre: canvas.width / 2,
                current: current.pan.width, band: comfort.minX...comfort.maxX, middle: visible.midX
            ),
            height: pan(
                content: fitted.minY + CGFloat(caret.y) * fitted.height, centre: canvas.height / 2,
                current: current.pan.height, band: comfort.minY...comfort.maxY, middle: visible.midY
            )
        )
        let limit = CanvasViewport.panLimit(canvas: canvas, picture: fitted.size, effectiveZoom: scale, margin: margin)
        let next = PictureViewport(zoom: zoom, pan: CanvasViewport.clamped(moved, to: limit))
        return next == current ? nil : next
    }

    /// Zoomed in only from the fit, and never out: a zoom the user chose is theirs.
    private func typingZoom(from zoom: CGFloat, fittedWidth: CGFloat) -> CGFloat {
        guard zoom <= 1.01, pointSize.width > 0 else { return zoom }
        let readable = Self.readableScale * pointSize.width / (fittedWidth * baseScale)
        return max(zoom, CanvasViewport.clampedZoom(readable))
    }
}
