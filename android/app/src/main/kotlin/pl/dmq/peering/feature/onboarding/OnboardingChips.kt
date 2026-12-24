package pl.dmq.peering.feature.onboarding

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** Small tiles afloat on a step's photograph, spread down it from side to side. The words below say the same, so they are not read out. */
@Composable
internal fun OnboardingChips(chips: List<Chip>, isShown: Boolean, modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxSize().padding(start = 18.dp, end = 18.dp, top = 96.dp, bottom = 22.dp).clearAndSetSemantics { contentDescription = "" },
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        chips.forEachIndexed { index, chip ->
            Tile(chip, index, isShown, Modifier.align(if (index % 2 == 0) Alignment.Start else Alignment.End))
        }
    }
}

@Composable
private fun Tile(chip: Chip, index: Int, isShown: Boolean, modifier: Modifier) {
    val moves = rememberMoves()
    var arrived by remember { mutableStateOf(false) }
    LaunchedEffect(isShown) {
        if (isShown) delay(350L + index * 180L)
        arrived = isShown
    }
    val arrival by animateFloatAsState(if (arrived) 1f else 0f, spring(dampingRatio = 0.75f, stiffness = 300f), label = "chip")
    val floating = rememberInfiniteTransition(label = "float")
    val lift by floating.animateFloat(
        if (moves) 3f else 0f,
        if (moves) -4f else 0f,
        infiniteRepeatable(tween(2_400 + index * 500, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "lift",
    )
    Row(
        modifier
            .graphicsLayer {
                alpha = arrival.coerceIn(0f, 1f)
                if (moves) {
                    scaleX = 0.9f + 0.1f * arrival
                    scaleY = 0.9f + 0.1f * arrival
                    translationY = ((1f - arrival) * 14f + lift).dp.toPx()
                }
            }
            .clip(PillShape)
            // Darkened rather than the usual card tone: it lies on a photograph, which may be any brightness.
            .background(PeeringColors.onInk.copy(alpha = 0.55f))
            .padding(horizontal = 14.dp, vertical = 11.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(chip.icon, null, tint = PeeringColors.accent, modifier = Modifier.size(16.dp))
        Text(stringResource(chip.text), style = PeeringText.footnoteMedium, color = PeeringColors.ink)
    }
}
