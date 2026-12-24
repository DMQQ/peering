package pl.dmq.peering.feature.agents

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.animation.core.withInfiniteAnimationFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import kotlin.math.cos
import kotlin.math.sin
import kotlinx.coroutines.delay
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringShapes

/** Each piece of the empty chat arrives on its own delay, rising from below with a little overshoot. */
@Composable
internal fun Modifier.arrives(order: Int): Modifier {
    val still = rememberReducedMotion()
    val progress = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        delay(50L + order * 60L)
        progress.animateTo(1f, spring(dampingRatio = 0.72f, stiffness = 130f))
    }
    return graphicsLayer {
        val now = progress.value
        alpha = now.coerceIn(0f, 1f)
        if (!still) {
            translationY = (1f - now) * 22.dp.toPx()
            scaleX = 0.94f + 0.06f * now
            scaleY = scaleX
        }
    }
}

/** Who is on the other end: the mark floating on its tile, two rings leaving it and a dot going round. */
@Composable
internal fun AgentTile(agentID: String) {
    val still = rememberReducedMotion()
    var seconds by remember { mutableStateOf(0.0) }
    LaunchedEffect(still) {
        while (!still) withInfiniteAnimationFrameMillis { seconds = it / 1000.0 }
    }
    Box(Modifier.height(100.dp).scale(0.8f), contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(160.dp)) {
            repeat(2) { ring ->
                val phase = if (still) 0.5f else ((seconds / 3.6 + ring * 0.5) % 1.0).toFloat()
                val side = (88 + 72 * phase).dp.toPx()
                drawRoundRect(
                    color = PeeringColors.ink.copy(alpha = 0.4f * (1 - phase)),
                    topLeft = Offset((size.width - side) / 2, (size.height - side) / 2),
                    size = Size(side, side),
                    cornerRadius = CornerRadius((28 + 22 * phase).dp.toPx()),
                    style = Stroke(1.dp.toPx()),
                )
            }
            val turn = seconds * 0.9
            val orbit = Offset((66.dp.toPx() * cos(turn)).toFloat(), (36.3.dp.toPx() * sin(turn)).toFloat())
            drawCircle(PeeringColors.ink, radius = 2.5.dp.toPx(), center = center + orbit)
        }
        val shape = peeringShapes.large
        Box(
            Modifier
                .offset(y = (sin(seconds * 1.5) * 4).toFloat().dp)
                .scale(1f + (sin(seconds * 1.5 + 1) * 0.015).toFloat())
                .size(88.dp)
                .clip(shape)
                .background(PeeringColors.ink.copy(alpha = 0.14f))
                .border(1.dp, Brush.verticalGradient(listOf(PeeringColors.ink.copy(alpha = 0.55f), PeeringColors.ink.copy(alpha = 0.1f))), shape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(AgentBrand.of(agentID).icon(), contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(44.dp))
        }
    }
}
