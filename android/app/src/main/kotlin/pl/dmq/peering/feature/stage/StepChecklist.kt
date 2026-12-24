package pl.dmq.peering.feature.stage

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.recovery.ReconnectChecklist
import pl.dmq.peering.session.recovery.ReconnectChecklist.State
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

internal data class ChecklistRow(val title: String, val state: State)

/** Steps with the finished ones ticked, the one under way spinning, the rest faint. Connecting and reconnecting share it. */
@Composable
internal fun StepChecklist(rows: List<ChecklistRow>, capacity: Int, modifier: Modifier = Modifier) {
    // Room for the longest list, so a shorter one leaves the first rows where they are.
    Column(
        modifier.fillMaxWidth().heightIn(min = ROW_HEIGHT * capacity + ROW_GAP * (capacity - 1)),
        verticalArrangement = Arrangement.spacedBy(ROW_GAP),
    ) {
        rows.forEachIndexed { index, row -> Step(index, row) }
    }
}

@Composable
private fun Step(index: Int, row: ChecklistRow) {
    // Each row arrives a beat after the one above it, once, when the list first appears.
    val arrival = remember { Animatable(0f) }
    LaunchedEffect(Unit) { arrival.animateTo(1f, tween(ARRIVAL_MS, delayMillis = index * ARRIVAL_STAGGER_MS, easing = Motion.glide)) }
    Row(
        Modifier.graphicsLayer {
            alpha = arrival.value
            translationY = (1f - arrival.value) * ARRIVAL_RISE_DP.dp.toPx()
        },
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(ROW_HEIGHT), contentAlignment = Alignment.Center) {
            AnimatedContent(
                targetState = row.state,
                transitionSpec = { (fadeIn(tween(STATE_MS)) + scaleIn(tween(STATE_MS), 0.5f)) togetherWith (fadeOut(tween(STATE_MS)) + scaleOut(tween(STATE_MS), 0.5f)) },
                label = "stepMark",
            ) { state -> StepMark(state) }
        }
        Text(
            text = row.title,
            style = if (row.state == State.Current) PeeringText.body.copy(fontWeight = FontWeight.SemiBold) else PeeringText.body,
            color = PeeringColors.ink.copy(alpha = if (row.state == State.Pending) 0.4f else 0.95f),
        )
    }
}

@Composable
private fun StepMark(state: State) {
    when (state) {
        State.Done -> Icon(AppIcons.checkCircleFilled, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.85f), modifier = Modifier.size(20.dp))
        State.Current -> PeeringSpinner(size = 16.dp, color = PeeringColors.ink)
        State.Pending -> Box(Modifier.padding(2.dp).size(14.dp).border(1.5.dp, PeeringColors.ink.copy(alpha = 0.25f), CircleShape))
    }
}

private val ROW_HEIGHT = 22.dp
private val ROW_GAP = 10.dp

private const val ARRIVAL_MS = 500
private const val ARRIVAL_STAGGER_MS = 60
private const val ARRIVAL_RISE_DP = 6f
private const val STATE_MS = 450
