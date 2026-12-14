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
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.recovery.ReconnectChecklist
import pl.dmq.peering.session.recovery.ReconnectChecklist.State
import pl.dmq.peering.session.recovery.ReconnectChecklist.Step
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The reconnect's own steps: finished ones ticked, the one under way spinning, the rest faint. */
@Composable
internal fun ReconnectingSteps(checklist: ReconnectChecklist, attempt: Int, modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxWidth().heightIn(min = FULL_LIST_HEIGHT),
        verticalArrangement = Arrangement.spacedBy(ROW_GAP),
    ) {
        checklist.rows.forEachIndexed { index, row -> StepRow(index, row, attempt) }
    }
}

@Composable
private fun StepRow(index: Int, row: ReconnectChecklist.Row, attempt: Int) {
    // Each row arrives a beat after the one above it, once, when the list first appears.
    val arrival = remember { Animatable(0f) }
    LaunchedEffect(Unit) { arrival.animateTo(1f, tween(ARRIVAL_MS, delayMillis = index * ARRIVAL_STAGGER_MS, easing = Motion.glide)) }
    Row(
        Modifier.graphicsLayer {
            alpha = arrival.value
            translationY = (1f - arrival.value) * ARRIVAL_RISE_DP.dp.toPx()
        },
        horizontalArrangement = Arrangement.spacedBy(10.dp),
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
            text = title(row, attempt),
            style = if (row.state == State.Current) PeeringText.subheadlineSemibold else PeeringText.subheadline,
            color = PeeringColors.ink.copy(alpha = if (row.state == State.Pending) 0.4f else 0.95f),
        )
    }
}

@Composable
private fun StepMark(state: State) {
    when (state) {
        State.Done -> Icon(AppIcons.checkCircleFilled, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.85f), modifier = Modifier.size(ROW_HEIGHT))
        State.Current -> PeeringSpinner(size = 16.dp, color = PeeringColors.ink)
        State.Pending -> Box(Modifier.padding(2.dp).size(14.dp).border(1.5.dp, PeeringColors.ink.copy(alpha = 0.25f), CircleShape))
    }
}

@Composable
private fun title(row: ReconnectChecklist.Row, attempt: Int): String {
    val numbered = row.state == State.Current && attempt > 1
    return when (val step = row.step) {
        Step.LinkLost -> stringResource(R.string.reconnect_step_lost)
        Step.MoveToRelay -> stringResource(R.string.reconnect_step_move_relay)
        Step.WaitForHost -> stringResource(R.string.reconnect_step_wait_mac)
        Step.Secure -> stringResource(R.string.connecting_securing)
        Step.ResumePicture -> stringResource(R.string.reconnect_step_resume)
        is Step.ReachHost -> when (step.overRelay) {
            true -> if (numbered) stringResource(R.string.reconnect_step_reach_relay_attempt, attempt) else stringResource(R.string.reconnect_step_reach_relay)
            false -> if (numbered) stringResource(R.string.reconnect_step_reach_lan_attempt, attempt) else stringResource(R.string.reconnect_step_reach_lan)
            null -> if (numbered) stringResource(R.string.reconnect_step_reach_attempt, attempt) else stringResource(R.string.reconnect_step_reach)
        }
    }
}

private val ROW_HEIGHT = 18.dp
private val ROW_GAP = 6.dp

/** Room for five rows, the longest list, so a shorter one leaves the first rows where they are. */
private val FULL_LIST_HEIGHT = ROW_HEIGHT * 5 + ROW_GAP * 4
private const val ARRIVAL_MS = 500
private const val ARRIVAL_STAGGER_MS = 60
private const val ARRIVAL_RISE_DP = 6f
private const val STATE_MS = 450
