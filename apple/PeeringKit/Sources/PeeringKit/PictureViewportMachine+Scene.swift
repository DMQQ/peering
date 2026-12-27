import CoreGraphics

extension PictureViewportMachine {
    /// The screen as it is now: everything the machine's decisions depend on that is not its own state.
    public struct Scene: Equatable, Sendable {
        public var canvas: CGSize
        public var pixelSize: CGSize?
        /// The fit (or fill) scale; the picture's drawn zoom is this times the user's.
        public var baseScale: CGFloat
        public var topInset: CGFloat
        /// Where the chrome along the top (the status pill, the session tabs, the notch) stops covering the picture.
        public var roomTop: CGFloat
        /// Where a sheet or the keyboard bar starts at the bottom of the screen, nil when nothing covers it.
        public var coverTop: CGFloat?
        /// A sheet rests the picture this far above itself; nil, as for the keyboard bar, centres it in the room left.
        public var restingGap: CGFloat?
        /// How far a pan may bring a corner out from under the rails and notch.
        public var margin: CGSize

        public static let empty = Scene(canvas: .zero, pixelSize: nil, baseScale: 1, topInset: 0, coverTop: nil, restingGap: nil, margin: .zero)

        public init(canvas: CGSize, pixelSize: CGSize?, baseScale: CGFloat, topInset: CGFloat, roomTop: CGFloat? = nil, coverTop: CGFloat?, restingGap: CGFloat?, margin: CGSize) {
            self.canvas = canvas
            self.pixelSize = pixelSize
            self.baseScale = baseScale
            self.topInset = topInset
            self.roomTop = roomTop ?? topInset
            self.coverTop = coverTop
            self.restingGap = restingGap
            self.margin = margin
        }

        /// At or under this drawn scale a picture counts as fitted: it is placed above the cover outright, not moved by how much the cover hides.
        static let fittedLimit: CGFloat = 1.01

        var hasCanvas: Bool { canvas.width > 0 && canvas.height > 0 }

        func drawnHeight(zoom: CGFloat) -> CGFloat {
            CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize).height * baseScale * zoom
        }

        func panLimit(zoom: CGFloat) -> CGSize {
            guard hasCanvas else { return .zero }
            return CanvasViewport.panLimit(
                canvas: canvas,
                picture: CanvasGeometry.videoRect(bounds: canvas, pixelSize: pixelSize).size,
                effectiveZoom: baseScale * zoom,
                margin: margin
            )
        }

        /// What holds even mid-pinch, when the rest of the range is left alone: a narrow picture does not slide sideways.
        func centredIfNarrow(_ pan: CGSize, zoom: CGFloat) -> CGSize {
            guard hasCanvas, baseScale * zoom > 1, panLimit(zoom: zoom).width == 0 else { return pan }
            return CGSize(width: 0, height: pan.height)
        }

        /// Before a canvas is measured nothing is known to be out of range.
        func clamped(_ pan: CGSize, zoom: CGFloat) -> CGSize {
            hasCanvas ? CanvasViewport.clamped(pan, to: panLimit(zoom: zoom)) : pan
        }

        /// How far the fingers' viewport rises: a fitted picture goes to the middle of the room above the cover, or on top of it with a gap; a zoomed one by as much as the cover hides.
        func lift(for user: PictureViewport) -> CGFloat {
            guard hasCanvas, let coverTop, coverTop > 0 else { return 0 }
            let effective = baseScale * user.zoom
            if effective <= Self.fittedLimit {
                return CanvasViewport.keyboardLift(
                    canvas: canvas, pixelSize: pixelSize, effectiveZoom: effective,
                    topInset: topInset, visibleBottom: coverTop, restingGap: restingGap
                )
            }
            return CanvasViewport.zoomedKeyboardLift(
                canvas: canvas, pixelSize: pixelSize, effectiveZoom: effective,
                panY: user.pan.height, visibleBottom: coverTop
            )
        }

        func isFittedUnderCover(zoom: CGFloat) -> Bool {
            coverTop != nil && baseScale * zoom <= Self.fittedLimit
        }

        func fittedLift(zoom: CGFloat) -> CGFloat {
            lift(for: PictureViewport(zoom: zoom, pan: .zero))
        }

        /// Whether the picture can stay where it is: a turn of the phone, a picture of another shape or a rail that moved may put it out of range. A cover or the chrome along the top moves the range too, and that is left to the lift and to the next drag.
        func sharesPanRange(with other: Scene) -> Bool {
            canvas == other.canvas && pixelSize == other.pixelSize && baseScale == other.baseScale && margin == other.margin
        }
    }
}
