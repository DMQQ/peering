package pl.dmq.peering.feature.agents

import android.provider.Settings
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.loadingFade
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.peeringShapes
import kotlin.math.PI
import kotlin.math.sin

private const val SWELL_MILLIS = 1600
private const val ROW_LAG = 0.08f

/** A section label and three rows shaped like chat cards, so the page does not jump when the real ones arrive. */
@Composable
internal fun HubLoadingRows(modifier: Modifier = Modifier) {
    val phase = rememberSwell()
    Column(modifier.fillMaxWidth().loadingFade(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Bar(70.dp, 10.dp, phase, 0f, Modifier.padding(start = 2.dp))
        repeat(3) { Placeholder(phase, lag = it * ROW_LAG) }
    }
}

/** Held still where animations are turned off. */
@Composable
private fun rememberSwell(): State<Float> {
    val context = LocalContext.current
    val still = remember(context) { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    if (still) return remember { mutableFloatStateOf(0f) }
    return rememberInfiniteTransition(label = "swell")
        .animateFloat(0f, 1f, infiniteRepeatable(tween(SWELL_MILLIS, easing = LinearEasing)), label = "phase")
}

@Composable
private fun Placeholder(phase: State<Float>, lag: Float) {
    Row(
        Modifier.fillMaxWidth().clip(peeringShapes.medium).background(Color.White.copy(alpha = 0.07f)).padding(14.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(42.dp).clip(peeringShapes.small).swell(phase, lag))
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Bar(150.dp, 12.dp, phase, lag)
            Bar(96.dp, 9.dp, phase, lag)
        }
    }
}

@Composable
private fun Bar(width: Dp, height: Dp, phase: State<Float>, lag: Float, modifier: Modifier = Modifier) {
    Box(modifier.width(width).height(height).clip(PillShape).swell(phase, lag))
}

/** One brightness for a whole row, drifting down the list. Read while drawing, so nothing recomposes. */
private fun Modifier.swell(phase: State<Float>, lag: Float): Modifier = drawBehind {
    val wave = 0.5f + 0.5f * sin((phase.value - lag) * 2 * PI.toFloat())
    drawRect(Color.White.copy(alpha = 0.06f + 0.06f * wave))
}
