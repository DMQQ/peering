package pl.dmq.peering.feature.stage

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.repeatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pl.dmq.peering.ui.theme.PeeringColors

private val MARK_SIZE = 52.dp

/** An exclamation inside a ring that pops in, shakes once and sends out a single pulse, so a failed connection is noticed on the stage. */
@Composable
internal fun ConnectingFailureMark(modifier: Modifier = Modifier) {
    val pop = remember { Animatable(0f) }
    val shake = remember { Animatable(0f) }
    val pulse = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        coroutineScope {
            launch { pop.animateTo(1f, spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessMediumLow)) }
            launch {
                delay(SHAKE_DELAY_MS.toLong())
                shake.animateTo(1f, repeatable(SHAKES, tween(SHAKE_MS, easing = LinearEasing), RepeatMode.Reverse))
                shake.snapTo(0f)
            }
            launch { pulse.animateTo(1f, tween(PULSE_MS, delayMillis = SHAKE_DELAY_MS)) }
        }
    }
    Box(
        modifier
            .size(MARK_SIZE)
            .graphicsLayer {
                val scale = 0.4f + 0.6f * pop.value
                scaleX = scale
                scaleY = scale
                alpha = pop.value.coerceIn(0f, 1f)
                translationX = shake.value * SHAKE_DP.dp.toPx()
            },
    ) {
        Canvas(Modifier.size(MARK_SIZE)) {
            val centre = center
            val ring = size.minDimension / 2
            val grow = 1f + 0.9f * pulse.value
            drawCircle(PeeringColors.ink.copy(alpha = 0.7f * (1f - pulse.value)), radius = ring * grow, center = centre, style = Stroke(2.dp.toPx()))
            drawCircle(PeeringColors.ink, radius = ring - 1.5.dp.toPx(), center = centre, style = Stroke(3.dp.toPx()))
            val bar = 17.dp.toPx()
            val dot = 5.dp.toPx()
            val gap = 5.dp.toPx()
            val top = centre.y - (bar + gap + dot) / 2
            drawLine(PeeringColors.ink, Offset(centre.x, top + 2.dp.toPx()), Offset(centre.x, top + bar - 2.dp.toPx()), strokeWidth = 4.dp.toPx(), cap = StrokeCap.Round)
            drawCircle(PeeringColors.ink, radius = dot / 2, center = Offset(centre.x, top + bar + gap + dot / 2))
        }
    }
}

/** A check drawn in one stroke inside a ring that pops in, for the moment the session is up. */
@Composable
internal fun ConnectedMark(modifier: Modifier = Modifier) {
    val pop = remember { Animatable(0f) }
    val drawn = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        coroutineScope {
            launch { pop.animateTo(1f, spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessMediumLow)) }
            launch { drawn.animateTo(1f, tween(CHECK_MS, delayMillis = CHECK_DELAY_MS)) }
        }
    }
    Canvas(
        modifier
            .size(MARK_SIZE)
            .graphicsLayer {
                val scale = 0.4f + 0.6f * pop.value
                scaleX = scale
                scaleY = scale
                alpha = pop.value.coerceIn(0f, 1f)
            },
    ) {
        drawCircle(PeeringColors.accent)
        val inset = 15.dp.toPx()
        val width = size.width - inset * 2
        val height = size.height - inset * 2
        val check = Path().apply {
            moveTo(inset, inset + height / 2 + height * 0.05f)
            lineTo(inset + width * 0.36f, inset + height - height * 0.12f)
            lineTo(inset + width, inset + height * 0.12f)
        }
        val segment = Path()
        val measure = PathMeasure().also { it.setPath(check, false) }
        measure.getSegment(0f, measure.length * drawn.value, segment, true)
        drawPath(segment, PeeringColors.ink, style = Stroke(3.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

private const val SHAKES = 5
private const val SHAKE_MS = 60
private const val SHAKE_DELAY_MS = 200
private const val SHAKE_DP = 5f
private const val PULSE_MS = 900
private const val CHECK_MS = 300
private const val CHECK_DELAY_MS = 120
