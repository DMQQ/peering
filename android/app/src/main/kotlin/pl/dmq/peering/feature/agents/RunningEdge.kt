package pl.dmq.peering.feature.agents

import android.graphics.Matrix
import android.graphics.SweepGradient
import android.provider.Settings
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.theme.PeeringColors

/** Whether the system asks for no animation. */
@Composable
internal fun rememberReducedMotion(): Boolean {
    val context = LocalContext.current
    return remember(context) { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
}

/** A light travelling round the outline of a pill while [active]. */
internal fun Modifier.runningEdge(active: Boolean): Modifier = composed {
    if (!active || rememberReducedMotion()) return@composed Modifier
    val turn by rememberInfiniteTransition(label = "edge").animateFloat(
        initialValue = 0f,
        targetValue = 360f,
        animationSpec = infiniteRepeatable(tween(2400, easing = LinearEasing)),
        label = "turn",
    )
    drawWithContent {
        drawContent()
        val clear = PeeringColors.ink.copy(alpha = 0f).toArgb()
        val gradient = SweepGradient(
            center.x,
            center.y,
            intArrayOf(clear, PeeringColors.ink.toArgb(), clear, clear),
            floatArrayOf(0f, 0.12f, 0.3f, 1f),
        )
        gradient.setLocalMatrix(Matrix().apply { setRotate(turn, center.x, center.y) })
        drawRoundRect(
            brush = ShaderBrush(gradient),
            cornerRadius = CornerRadius(size.height / 2),
            style = Stroke(width = 1.2.dp.toPx()),
        )
    }
}
