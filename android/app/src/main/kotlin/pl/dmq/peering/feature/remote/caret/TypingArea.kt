package pl.dmq.peering.feature.remote.caret

import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import pl.dmq.peering.session.screen.viewport.PictureVisibleArea
import pl.dmq.peering.session.screen.viewport.ViewRect

/** What stands over the picture while a pointer is steered. The frames themselves outlive what they were measured on. */
internal data class SteeringCover(val landscape: Boolean, val chromeShown: Boolean, val panelOpen: Boolean, val keyboardShown: Boolean)

/** Where the canvas, the status bar and the keyboard bar are in the window, which says what part of the picture stays visible while typing. */
internal class TypingArea {
    var canvas by mutableStateOf<Rect?>(null)
    var status by mutableStateOf<Rect?>(null)
    var keyboardBar by mutableStateOf<Rect?>(null)
    var panel by mutableStateOf<Rect?>(null)
    var dock by mutableStateOf<Rect?>(null)

    /** [rect] of the window in dp of the canvas, or null until both are measured. */
    fun inCanvas(rect: Rect?, density: Double): ViewRect? {
        val origin = canvas ?: return null
        if (rect == null) return null
        return ViewRect(
            (rect.left - origin.left) / density,
            (rect.top - origin.top) / density,
            rect.width / density,
            rect.height / density,
        )
    }

    /** The uncovered part of the canvas while typing, in dp, or null until the bar has been measured. */
    fun visible(gap: Double, density: Double): ViewRect? {
        val canvasBounds = inCanvas(canvas, density) ?: return null
        val bar = inCanvas(keyboardBar, density) ?: return null
        return visibleCanvas(canvasBounds.width, canvasBounds.height, inCanvas(status, density)?.bottom, bar.top, gap)
    }

    /** The part of the canvas a steered pointer is kept inside, in dp, or null when nothing is left. */
    fun steering(density: Double, safeTop: Double, cover: SteeringCover): ViewRect? {
        val bounds = inCanvas(canvas, density) ?: return null
        val sheet = panel.takeIf { cover.panelOpen && !cover.landscape }
        val bar = keyboardBar.takeIf { cover.keyboardShown }
        val top = PictureVisibleArea.top(safeTop, inCanvas(status, density)?.bottom?.takeIf { cover.chromeShown }, cover.landscape)
        val bottom = PictureVisibleArea.bottom(
            canvasHeight = bounds.height,
            coverTop = inCanvas(sheet ?: bar, density)?.top,
            dockTop = inCanvas(dock, density)?.top,
            dockIsShowing = cover.chromeShown && !cover.landscape && !cover.keyboardShown,
        )
        return if (bottom > top) ViewRect(0.0, top, bounds.width, bottom - top) else null
    }
}

/**
 * The part of the canvas the picture is seen through while typing: from under the status pill, which floats over the
 * picture, to the top of the keyboard bar. Measured from the canvas's top alone, a caret in a browser's address bar was
 * placed under the pill. Null when nothing is left.
 */
internal fun visibleCanvas(canvasWidth: Double, canvasHeight: Double, statusBottom: Double?, barTop: Double, gap: Double): ViewRect? {
    val top = ((statusBottom ?: 0.0) + if (statusBottom != null) gap else 0.0).coerceAtLeast(0.0)
    val bottom = barTop.coerceAtMost(canvasHeight)
    if (canvasWidth <= 0 || bottom - top <= 0) return null
    return ViewRect(0.0, top, canvasWidth, bottom - top)
}

internal val LocalTypingArea = compositionLocalOf { TypingArea() }
/** Takes the text caret up again, or null while it is being followed. */
internal val LocalCaretResume = compositionLocalOf<(() -> Unit)?> { null }

@Composable
internal fun Modifier.reportsTypingCanvas(): Modifier {
    val area = LocalTypingArea.current
    return onGloballyPositioned { area.canvas = it.boundsInRoot() }
}

@Composable
internal fun Modifier.reportsTypingStatus(): Modifier {
    val area = LocalTypingArea.current
    return onGloballyPositioned { area.status = it.boundsInRoot() }
}

@Composable
internal fun Modifier.reportsTypingKeyboardBar(): Modifier {
    val area = LocalTypingArea.current
    return onGloballyPositioned { area.keyboardBar = it.boundsInRoot() }
}

@Composable
internal fun Modifier.reportsTypingPanel(): Modifier {
    val area = LocalTypingArea.current
    return onGloballyPositioned { area.panel = it.boundsInRoot() }
}

@Composable
internal fun Modifier.reportsChromeDock(): Modifier {
    val area = LocalTypingArea.current
    return onGloballyPositioned { area.dock = it.boundsInRoot() }
}
