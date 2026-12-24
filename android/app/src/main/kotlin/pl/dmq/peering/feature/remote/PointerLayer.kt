package pl.dmq.peering.feature.remote

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.VectorPainter
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.session.screen.pointer.StickPolicy
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.theme.PeeringColors

/**
 * What is drawn about the computer's pointer: the pointer itself, the rings that answer clicks and taps, and the stick
 * under a dragging finger. [pointerShown] is false while there is no single pointer to draw.
 */
@Composable
internal fun PointerLayer(state: CanvasUiState, pointerShown: Boolean, stickShown: Boolean, modifier: Modifier = Modifier) {
    val clickRing = remember { Animatable(0f) }
    LaunchedEffect(state.clicks) {
        if (state.clicks == 0) return@LaunchedEffect
        clickRing.snapTo(1f)
        delay(CLICK_RING_HOLD_MS)
        clickRing.animateTo(0f, tween(RING_FADE_MS))
    }
    val tapGrowth = remember { Animatable(0f) }
    val tapFade = remember { Animatable(0f) }
    LaunchedEffect(state.tap?.serial) {
        if (state.tap == null) return@LaunchedEffect
        tapFade.snapTo(1f)
        tapGrowth.snapTo(TAP_RING_START)
        tapGrowth.animateTo(1f, tween(TAP_RING_GROW_MS))
        delay(TAP_RING_HOLD_MS)
        tapFade.animateTo(0f, tween(RING_FADE_MS))
    }
    val hand = rememberVectorPainter(SessionIcons.holding)
    val arrow = rememberVectorPainter(SessionIcons.pointerArrow)
    Box(modifier.fillMaxSize()) {
        Canvas(Modifier.fillMaxSize()) {
            state.tap?.let { ring(it.at, tapFade.value, tapGrowth.value) }
            state.stick?.takeIf { stickShown }?.let { stick ->
                val centre = Offset(stick.origin.x.dp.toPx(), stick.origin.y.dp.toPx())
                val radius = (StickPolicy.DIAMETER / 2).dp.toPx()
                drawCircle(Color.White.copy(alpha = 0.10f), radius, centre)
                drawCircle(Color.White.copy(alpha = 0.30f), radius, centre, style = Stroke(1.5.dp.toPx()))
                val knob = centre + Offset(stick.knob.width.dp.toPx(), stick.knob.height.dp.toPx())
                drawCircle(Color.White.copy(alpha = 0.45f), (StickPolicy.KNOB_DIAMETER / 2).dp.toPx(), knob)
            }
            val pointer = state.pointer?.takeIf { pointerShown } ?: return@Canvas
            ring(pointer, clickRing.value, 1f)
            glyph(if (state.holding) hand else arrow, pointer, if (state.holding) PeeringColors.accent else Color.White)
        }
    }
}

private fun DrawScope.ring(at: ViewPoint, alpha: Float, scale: Float) {
    if (alpha <= 0f) return
    val centre = Offset(at.x.dp.toPx(), at.y.dp.toPx())
    val radius = RING_DIAMETER.toPx() / 2 * scale
    drawCircle(Color.White.copy(alpha = 0.3f * alpha), radius, centre)
    drawCircle(Color.White.copy(alpha = alpha), radius - 1.dp.toPx(), centre, style = Stroke(2.dp.toPx()))
}

/** The tip of the arrow sits a few dp inside its box, so the box is moved back to put it on the pointer. */
private fun DrawScope.glyph(painter: VectorPainter, at: ViewPoint, tint: Color) {
    val size = Size(GLYPH.toPx(), GLYPH.toPx())
    val corner = Offset(at.x.dp.toPx() - TIP_X.toPx(), at.y.dp.toPx() - TIP_Y.toPx())
    for ((shift, colour) in listOf(SHADOW.toPx() to Color.Black.copy(alpha = 0.9f), 0f to tint)) {
        translate(corner.x + shift, corner.y + shift) {
            with(painter) { draw(size, colorFilter = ColorFilter.tint(colour)) }
        }
    }
}

private val RING_DIAMETER = 40.dp
private val GLYPH = 25.dp
private val TIP_X = 0.dp
private val TIP_Y = 0.dp
private val SHADOW = 1.5.dp
private const val CLICK_RING_HOLD_MS = 340L
private const val TAP_RING_START = 0.6f
private const val TAP_RING_GROW_MS = 180
private const val TAP_RING_HOLD_MS = 400L
private const val RING_FADE_MS = 250
