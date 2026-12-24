package pl.dmq.peering.session.screen.viewport

/** The screen as it is now: everything [PictureViewportMachine] depends on that is not its own state. */
data class ViewportScene(
    val canvas: ViewSize = ViewSize.ZERO,
    val pixelSize: ViewSize? = null,
    /** The fit scale; the picture's drawn zoom is this times the user's. */
    val baseScale: Double = 1.0,
    val topInset: Double = 0.0,
    /** Where a sheet or the keyboard bar starts at the bottom of the screen, null when nothing covers it. */
    val coverTop: Double? = null,
    /** A sheet rests the picture this far above itself; null, as for the keyboard bar, centres it in the room left. */
    val restingGap: Double? = null,
    /** How far a pan may bring a corner out from under the rails and notch. */
    val margin: ViewSize = ViewSize.ZERO,
) {
    private val hasCanvas: Boolean get() = canvas.width > 0 && canvas.height > 0

    internal fun panLimit(zoom: Double): ViewSize {
        if (!hasCanvas) return ViewSize.ZERO
        val fitted = CanvasGeometry.videoRect(canvas, pixelSize)
        return CanvasViewport.panLimit(canvas, ViewSize(fitted.width, fitted.height), baseScale * zoom, margin)
    }

    /** What holds even mid pinch: a narrow picture does not slide sideways. */
    internal fun centredIfNarrow(pan: ViewSize, zoom: Double): ViewSize {
        if (!hasCanvas || baseScale * zoom <= 1 || panLimit(zoom).width != 0.0) return pan
        return ViewSize(0.0, pan.height)
    }

    /** Before a canvas is measured nothing is known to be out of range. */
    internal fun clamped(pan: ViewSize, zoom: Double): ViewSize =
        if (hasCanvas) CanvasViewport.clamped(pan, panLimit(zoom)) else pan

    /** How far the fingers' viewport rises: a fitted picture into the room above the cover, a zoomed one by what is hidden. */
    internal fun lift(user: PictureViewport): Double {
        val top = coverTop
        if (!hasCanvas || top == null || top <= 0) return 0.0
        val effective = baseScale * user.zoom
        if (effective <= CanvasViewport.FITTED_LIMIT) {
            return CanvasViewport.keyboardLift(canvas, pixelSize, effective, topInset, top, restingGap)
        }
        return CanvasViewport.zoomedKeyboardLift(canvas, pixelSize, effective, user.pan.height, top)
    }

    internal fun isFittedUnderCover(zoom: Double): Boolean =
        coverTop != null && baseScale * zoom <= CanvasViewport.FITTED_LIMIT

    /** A turn of the phone, another picture shape or a moved rail changes the range a pan is allowed in; a cover does not. */
    internal fun sharesPanRange(other: ViewportScene): Boolean =
        canvas == other.canvas && pixelSize == other.pixelSize && baseScale == other.baseScale && margin == other.margin
}
