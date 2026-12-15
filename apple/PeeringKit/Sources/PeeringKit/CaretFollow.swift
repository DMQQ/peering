import CoreGraphics
import RemoteCore

/// Keeps the Mac's text caret readable and in view while typing. A fitted picture is zoomed in once with the caret in the middle; after that the picture moves only once the caret nears an edge of what is visible, and only as far as brings it back, so typing along a line slides it gently instead of swinging it.
///
/// The picture always covers the whole visible area: centring a caret near the Mac's own edge pulled the picture's edge into the middle of the phone and left half the screen empty.
public struct CaretFollow {
    /// One Mac point drawn this many phone points keeps 13-point form text at about 10.
    static let readableScale: CGFloat = 0.75
    /// How close to an edge of the visible area, as a share of its size, the caret may come before the picture follows it.
    static let edgeShare: CGFloat = 0.15
    /// Farther than this between two reports, as a share of the Mac's screen, the caret did not move with typing: it wrapped to a new line, or it is a terminal app's cursor parked for a moment while the app redraws.
    static let jumpShare = 0.05

    public var canvas: CGSize
    public var pixelSize: CGSize?
    /// The Mac's size in points, which says how far to zoom for its text to be readable.
    public var pointSize: CGSize
    /// What the picture is scaled by under the user's zoom: above 1 when it fills the screen.
    public var baseScale: CGFloat
    /// The part of the canvas left uncovered while typing.
    public var visible: CGRect

    public init(canvas: CGSize, pixelSize: CGSize?, pointSize: CGSize, baseScale: CGFloat, visible: CGRect) {
        self.canvas = canvas
        self.pixelSize = pixelSize
        self.pointSize = pointSize
        self.baseScale = baseScale
        self.visible = visible
    }

    /// Where the picture should go to show `caret`, or nil when it already shows it. `heading` is where a glide is taking the picture, if one is: the caret is judged against that, since the picture lags it mid-glide,
    /// and judged against the picture a keystroke pulled the target back, so the picture stopped and started again with each one.
    public func viewport(showing caret: NormalizedPoint, from current: PictureViewport, heading: PictureViewport? = nil) -> PictureViewport? {
        let base = heading ?? current
        let fitted = CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize)
        guard fitted.width > 0, fitted.height > 0, baseScale > 0, visible.width > 0, visible.height > 0 else { return nil }
        let zoom = typingZoom(from: base.zoom, fittedWidth: fitted.width)
        let scale = baseScale * zoom
        let rezoomed = zoom != base.zoom

        func pan(caret: CGFloat, picture: ClosedRange<CGFloat>, centre: CGFloat, visible: ClosedRange<CGFloat>, current: CGFloat) -> CGFloat {
            func drawn(_ point: CGFloat, panned pan: CGFloat) -> CGFloat { centre + (point - centre) * scale + pan }
            let low = drawn(picture.lowerBound, panned: 0)
            let high = drawn(picture.upperBound, panned: 0)
            let span = visible.upperBound - visible.lowerBound
            // Narrower than the visible span, the picture can only be centred in it.
            if high - low <= span { return (visible.lowerBound + visible.upperBound - low - high) / 2 }
            var pan = current
            if rezoomed {
                pan = (visible.lowerBound + visible.upperBound) / 2 - drawn(caret, panned: 0)
            } else {
                let margin = span * Self.edgeShare
                let at = drawn(caret, panned: current)
                pan += max(0, visible.lowerBound + margin - at) - max(0, at - (visible.upperBound - margin))
            }
            return min(max(pan, visible.upperBound - high), visible.lowerBound - low)
        }

        let next = PictureViewport(zoom: zoom, pan: CGSize(
            width: pan(
                caret: fitted.minX + CGFloat(caret.x) * fitted.width, picture: fitted.minX...fitted.maxX,
                centre: canvas.width / 2, visible: visible.minX...visible.maxX, current: base.pan.width
            ),
            height: pan(
                caret: fitted.minY + CGFloat(caret.y) * fitted.height, picture: fitted.minY...fitted.maxY,
                centre: canvas.height / 2, visible: visible.minY...visible.maxY, current: base.pan.height
            )
        ))
        return next == base ? nil : next
    }

    /// Whether the caret went from `followed` to `caret` in one jump rather than by typing.
    public static func isJump(from followed: NormalizedPoint, to caret: NormalizedPoint) -> Bool {
        abs(caret.x - followed.x) > jumpShare || abs(caret.y - followed.y) > jumpShare
    }

    /// How long a caret report waits before the picture answers it. Typing is answered at once. A jump waits to see the caret stay, since a terminal app redrawing parks its cursor elsewhere for a moment. The first placement waits for the keyboard's end frame and the bar's first layout, which land a frame or two apart.
    public static func delay(before caret: NormalizedPoint?, followed: NormalizedPoint?, isFollowing: Bool) -> Duration {
        guard isFollowing else { return .milliseconds(50) }
        guard let followed, let caret, isJump(from: followed, to: caret) else { return .zero }
        return .milliseconds(250)
    }

    /// Zoomed in only from the fit, and never out: a zoom the user chose is theirs.
    private func typingZoom(from zoom: CGFloat, fittedWidth: CGFloat) -> CGFloat {
        guard zoom <= 1.01, pointSize.width > 0 else { return zoom }
        let readable = Self.readableScale * pointSize.width / (fittedWidth * baseScale)
        return max(zoom, CanvasViewport.clampedZoom(readable))
    }
}
