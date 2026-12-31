package pl.dmq.peering.session.screen.viewport

import kotlin.math.max

/** The part of the canvas a followed pointer has to stay in: from under the chrome along the top to whatever stands over the foot of the picture. */
object PictureVisibleArea {
    /** [chromeBottom] is the foot of the pill and the session tabs, which float over the picture upright and stand beside it sideways. */
    fun top(safeTop: Double, chromeBottom: Double?, isSideways: Boolean): Double =
        if (isSideways) safeTop else max(safeTop, chromeBottom ?: 0.0)

    /** [coverTop] is the top of an open sheet or the keyboard bar. The dock is asked about separately because the frame it reported outlives it. */
    fun bottom(canvasHeight: Double, coverTop: Double?, dockTop: Double?, dockIsShowing: Boolean): Double =
        listOfNotNull(coverTop, dockTop.takeIf { dockIsShowing }).filter { it > 0 && it < canvasHeight }.minOrNull() ?: canvasHeight
}
