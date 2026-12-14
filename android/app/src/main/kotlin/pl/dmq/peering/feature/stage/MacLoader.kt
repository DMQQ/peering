package pl.dmq.peering.feature.stage

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.theme.PeeringColors

/** A small Mac drawn as a line, with a stroke of light running round it while the connection forms. */
@Composable
internal fun MacLoader(modifier: Modifier = Modifier, size: Dp = 34.dp) {
    val head by rememberInfiniteTransition(label = "macLoader").animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(LOOP_MS, easing = LinearEasing), RepeatMode.Restart),
        label = "head",
    )
    Canvas(modifier.size(size, size * HEIGHT_PER_WIDTH)) {
        val outline = LaptopOutline(this)
        val stroke = Stroke(width = LINE_DP.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        outline.paths.forEach { drawPath(it, PeeringColors.ink.copy(alpha = TRACK_ALPHA), style = stroke) }
        // A trim cannot wrap past the end, so the tail that crossed the start is drawn from the end.
        outline.draw(this, maxOf(0f, head - TAIL), head, stroke)
        if (head < TAIL) outline.draw(this, 1f - (TAIL - head), 1f, stroke)
    }
}

/** A laptop as two strokes, the screen and the base under it, trimmed together as if they were one path. */
private class LaptopOutline(scope: DrawScope) {
    val paths: List<Path>
    private val measures: List<PathMeasure>
    private val lengths: List<Float>

    init {
        val width = scope.size.width
        val height = scope.size.height
        val screen = Path().apply {
            addRoundRect(RoundRect(Rect(width * 0.12f, 0f, width * 0.88f, height * 0.8f), CornerRadius(width * 0.06f)))
        }
        val baseY = height - height * 0.06f
        val base = Path().apply {
            moveTo(0f, baseY)
            lineTo(width, baseY)
        }
        paths = listOf(screen, base)
        measures = paths.map { PathMeasure().also { measure -> measure.setPath(it, false) } }
        lengths = measures.map { it.length }
    }

    fun draw(scope: DrawScope, from: Float, to: Float, stroke: Stroke) {
        val total = lengths.sum()
        var offset = 0f
        measures.forEachIndexed { index, measure ->
            val start = (from * total - offset).coerceIn(0f, lengths[index])
            val end = (to * total - offset).coerceIn(0f, lengths[index])
            if (end > start) {
                val segment = Path()
                measure.getSegment(start, end, segment, true)
                scope.drawPath(segment, PeeringColors.ink, style = stroke)
            }
            offset += lengths[index]
        }
    }
}

private const val LOOP_MS = 1_600
private const val TAIL = 0.3f
private const val TRACK_ALPHA = 0.22f
private const val LINE_DP = 1.6f
private const val HEIGHT_PER_WIDTH = 0.68f
