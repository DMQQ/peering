import CoreGraphics

/// Where the picture rests while the keyboard or a sheet covers the bottom of the screen, decided from the screen as it is and the move in progress, never from what an earlier call did.
public struct PictureRest: Equatable, Sendable {
    public var viewport: PictureViewport
    /// How far a zoomed picture has been raised, to give back when the cover goes. Always 0 for a fitted one, which is placed outright.
    public var zoomedLift: CGFloat

    public struct Scene: Sendable {
        public var canvas: CGSize
        public var pixelSize: CGSize?
        /// The fit (or fill) scale; the picture's drawn zoom is this times the user's.
        public var baseScale: CGFloat
        public var topInset: CGFloat
        /// A sheet rests the picture this far above itself; nil, as for the keyboard bar, centres it in the room left.
        public var restingGap: CGFloat?

        public init(canvas: CGSize, pixelSize: CGSize?, baseScale: CGFloat, topInset: CGFloat, restingGap: CGFloat?) {
            self.canvas = canvas
            self.pixelSize = pixelSize
            self.baseScale = baseScale
            self.topInset = topInset
            self.restingGap = restingGap
        }
    }

    static let fittedLimit: CGFloat = 1.01

    /// How far a picture at `zoom` is raised to clear a cover, or nil when it is zoomed in or nothing covers it.
    public static func fittedLift(zoom: CGFloat, coverTop: CGFloat?, scene: Scene) -> CGFloat? {
        let effective = scene.baseScale * zoom
        guard effective <= fittedLimit, let coverTop else { return nil }
        return CanvasViewport.keyboardLift(
            canvas: scene.canvas,
            pixelSize: scene.pixelSize,
            effectiveZoom: effective,
            topInset: scene.topInset,
            visibleBottom: coverTop,
            restingGap: scene.restingGap
        )
    }

    /// Where `heading` (the viewport on screen, or the end of the move running now) should come to rest, or nil when it is already right.
    /// A fitted picture goes to the middle or above the cover outright. A zoomed one is moved by as much as the cover hides and given back after.
    public static func place(
        heading: PictureViewport,
        zoomedLift: CGFloat,
        coverTop: CGFloat?,
        scene: Scene,
        clamp: (CGSize) -> CGSize
    ) -> PictureRest? {
        let effective = scene.baseScale * heading.zoom
        guard effective > fittedLimit else {
            let lift = fittedLift(zoom: heading.zoom, coverTop: coverTop, scene: scene) ?? 0
            return PictureRest(
                viewport: PictureViewport(zoom: heading.zoom, pan: CGSize(width: heading.pan.width, height: -lift)),
                zoomedLift: 0
            )
        }
        let unliftedY = heading.pan.height + zoomedLift
        guard let coverTop else {
            guard zoomedLift > 0 else { return nil }
            let back = clamp(CGSize(width: heading.pan.width, height: unliftedY))
            return PictureRest(viewport: PictureViewport(zoom: heading.zoom, pan: back), zoomedLift: 0)
        }
        let lift = CanvasViewport.zoomedKeyboardLift(
            canvas: scene.canvas,
            pixelSize: scene.pixelSize,
            effectiveZoom: effective,
            panY: unliftedY,
            visibleBottom: coverTop
        )
        return PictureRest(
            viewport: PictureViewport(zoom: heading.zoom, pan: CGSize(width: heading.pan.width, height: unliftedY - lift)),
            zoomedLift: lift
        )
    }
}
