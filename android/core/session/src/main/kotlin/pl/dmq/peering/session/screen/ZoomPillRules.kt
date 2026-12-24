package pl.dmq.peering.session.screen

/** When the "NNN%" reset pill is on screen and where, in dp of the canvas. */
object ZoomPillRules {
    private const val ZOOMED_ABOVE = 1.01
    private const val GAP = 8.0

    /** The height a finger can hit; the capsule drawn inside it is shorter. */
    const val TOUCH_HEIGHT = 44.0

    fun shown(zoom: Double, mosaic: Boolean, panelInTheWay: Boolean, pillExpanded: Boolean, holdDragging: Boolean): Boolean =
        zoom > ZOOMED_ABOVE && !mosaic && !panelInTheWay && !pillExpanded && !holdDragging

    /** Just above the keyboard bar while typing, where the thumb is; else under the status bar where one runs along the top. */
    fun top(statusBottom: Double?, safeTop: Double, keyboardBarTop: Double?): Double =
        if (keyboardBarTop != null) keyboardBarTop - GAP - TOUCH_HEIGHT else (statusBottom ?: safeTop) + GAP
}
