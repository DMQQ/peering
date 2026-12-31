package pl.dmq.peering.feature.stage

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.max
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pl.dmq.peering.feature.onboarding.rememberMoves
import pl.dmq.peering.session.recovery.ConnectProgress
import pl.dmq.peering.session.recovery.SpinnerArc
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.computer.LocalComputerFrame
import pl.dmq.peering.ui.theme.PeeringColors

/**
 * An arc that circles the computer while the connection works, longer as each step is reached. When the session is up the arc
 * gives way to a ring that closes in the state blue, fills, and has a check drawn on it.
 */
@Composable
internal fun ConnectProgressMark(stage: Int, isComplete: Boolean, modifier: Modifier = Modifier, diameter: Dp = 58.dp) {
    val moves = rememberMoves()
    var reached by remember { mutableDoubleStateOf(ConnectProgress.fraction(stage, 0.0)) }
    var clock by remember { mutableLongStateOf(0L) }
    LaunchedEffect(stage) {
        var began = -1L
        while (true) {
            val now = withFrameMillis { it }
            if (began < 0) began = now
            clock = now
            val target = ConnectProgress.fraction(stage, (now - began) / 1_000.0)
            // Eased toward the target so a step that arrives lengthens the arc rather than jumping it.
            reached = maxOf(reached, reached + (target - reached) * if (moves) 0.12 else 1.0)
        }
    }
    val closed = remember { Animatable(0f) }
    val drawn = remember { Animatable(0f) }
    LaunchedEffect(isComplete) {
        if (!isComplete) return@LaunchedEffect
        if (!moves) {
            closed.snapTo(1f)
            drawn.snapTo(1f)
            return@LaunchedEffect
        }
        coroutineScope {
            launch { delay(60); closed.animateTo(1f, tween(320, easing = LinearOutSlowInEasing)) }
            launch { delay(240); drawn.animateTo(1f, tween(240, easing = LinearOutSlowInEasing)) }
        }
    }
    Box(modifier.size(diameter), contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(diameter)) {
            val line = max(2.5.dp, diameter * 0.055f).toPx()
            drawCircle(PeeringColors.ink.copy(alpha = 0.16f), style = Stroke(line))
            if (!isComplete) drawWaiting(reached, if (moves) clock else null, line)
            drawCompletion(closed.value, drawn.value, line)
        }
        Icon(LocalComputerFrame.current.glyph, null, Modifier.size(diameter * 0.36f).alpha(if (isComplete) 0f else 0.85f), PeeringColors.ink)
    }
}

/** Without a [clock] (animations off) the arc rests at the top. */
private fun DrawScope.drawWaiting(reached: Double, clock: Long?, line: Float) {
    val length = SpinnerArc.length(reached) * (clock?.let(SpinnerArc::breath) ?: 1.0)
    val start = -90f + (clock?.let(SpinnerArc::turnDegrees)?.toFloat() ?: 0f)
    drawArc(PeeringColors.ink, start, (length * 360).toFloat(), useCenter = false, style = Stroke(line, cap = StrokeCap.Round))
}

private fun DrawScope.drawCompletion(closed: Float, drawn: Float, line: Float) {
    if (closed > 0f) {
        drawCircle(PeeringColors.accent.copy(alpha = closed), radius = size.minDimension / 2 * (0.5f + 0.5f * closed))
        drawArc(PeeringColors.accent, -90f, 360f * closed, useCenter = false, style = Stroke(line, cap = StrokeCap.Round))
    }
    if (drawn <= 0f) return
    val width = size.width * 0.3f
    val height = size.height * 0.22f
    val corner = center - Offset(width / 2, height / 2)
    val check = Path().apply {
        moveTo(corner.x, corner.y + height * 0.55f)
        lineTo(corner.x + width * 0.36f, corner.y + height * 0.88f)
        lineTo(corner.x + width, corner.y + height * 0.12f)
    }
    val segment = Path()
    PathMeasure().apply { setPath(check, false) }.let { it.getSegment(0f, it.length * drawn, segment, true) }
    drawPath(segment, PeeringColors.ink, style = Stroke(line, cap = StrokeCap.Round, join = StrokeJoin.Round))
}

private val ComputerFrame.glyph: ImageVector
    get() = when (this) {
        ComputerFrame.MacBook, ComputerFrame.OlderMacBook -> AppIcons.computer
        ComputerFrame.IMac, ComputerFrame.MacMini, ComputerFrame.WindowsPc -> AppIcons.display
    }
