package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsTopHeight
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.caret.SteeringCover
import pl.dmq.peering.feature.remote.caret.TypingArea

/**
 * Tells the picture what the screen around it looks like: where a sheet or the keyboard bar starts, and the chrome a
 * pan may bring a corner out from under. The Apps sheet is a short visit, so the picture stays where it was under it.
 */
@Composable
internal fun SurroundingsEffect(canvas: RemoteCanvasPresenter, area: TypingArea, screen: SessionScreenState, landscape: Boolean, inset: Boolean) {
    val density = LocalDensity.current
    val scale = density.density.toDouble()
    val panel = screen.openPanel
    val safeTop = WindowInsets.statusBars.getTop(density) / scale
    SideEffect {
        canvas.visibleArea = { area.steering(scale, safeTop, SteeringCover(landscape, !screen.immersive, screen.openPanel != null, screen.keyboardShown)) }
    }
    if (panel == SessionPanel.SOURCES && !landscape) return
    // A sheet floats over the picture sideways, which stays where it is.
    val sheet = area.inCanvas(area.panel, scale)?.takeIf { panel != null && !landscape }
    val bar = area.inCanvas(area.keyboardBar, scale)?.takeIf { screen.keyboardShown }
    val cover = sheet ?: bar
    val surroundings = Surroundings(
        topInset = safeTop,
        coverTop = cover?.top?.takeIf { it > 0 },
        restingGap = if (sheet != null) SHEET_GAP else null,
        chrome = listOfNotNull(area.inCanvas(area.status, scale), area.inCanvas(area.dock, scale).takeUnless { screen.keyboardShown }),
        inset = if (inset) PICTURE_INSET else 0.0,
    )
    LaunchedEffect(surroundings) { canvas.surround(surroundings) }
}

/** A zoomed or lifted picture runs to the top of the screen, where the clock was read over the computer's menu bar. */
@Composable
internal fun StatusBarBacking() {
    Column {
        Box(Modifier.fillMaxWidth().windowInsetsTopHeight(WindowInsets.statusBars).background(Color.Black))
        Box(Modifier.fillMaxWidth().height(10.dp).background(Brush.verticalGradient(listOf(Color.Black, Color.Transparent))))
    }
}

private const val SHEET_GAP = 8.0
private const val PICTURE_INSET = 0.07
