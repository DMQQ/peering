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
import pl.dmq.peering.feature.remote.CanvasRect

/** Where the canvas, the status bar and the keyboard bar are in the window, which says what part of the picture stays visible while typing. */
internal class TypingArea {
    var canvas by mutableStateOf<Rect?>(null)
    var status by mutableStateOf<Rect?>(null)
    var keyboardBar by mutableStateOf<Rect?>(null)

    /** The uncovered part of the canvas in canvas pixels, or null until the bar has been measured. */
    fun visible(gap: Double): CanvasRect? {
        val canvasBounds = canvas ?: return null
        val bar = keyboardBar ?: return null
        return visibleCanvas(
            canvasWidth = canvasBounds.width.toDouble(),
            canvasHeight = canvasBounds.height.toDouble(),
            statusBottom = status?.let { it.bottom - canvasBounds.top }?.toDouble(),
            barTop = (bar.top - canvasBounds.top).toDouble(),
            gap = gap,
        )
    }
}

/**
 * The part of the canvas the picture is seen through while typing: from under the status pill, which floats over the
 * picture, to the top of the keyboard bar. Measured from the canvas's top alone, a caret in a browser's address bar was
 * placed under the pill. Null when nothing is left.
 */
internal fun visibleCanvas(canvasWidth: Double, canvasHeight: Double, statusBottom: Double?, barTop: Double, gap: Double): CanvasRect? {
    val top = ((statusBottom ?: 0.0) + if (statusBottom != null) gap else 0.0).coerceAtLeast(0.0)
    val bottom = barTop.coerceAtMost(canvasHeight)
    if (canvasWidth <= 0 || bottom - top <= 0) return null
    return CanvasRect(0.0, top, canvasWidth, bottom - top)
}

internal val LocalTypingArea = compositionLocalOf { TypingArea() }
internal val LocalCaretFollower = compositionLocalOf<CaretFollower?> { null }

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
