package pl.dmq.peering.feature.stage

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.session.recovery.ReconnectChecklist
import pl.dmq.peering.session.recovery.ReconnectChecklist.State
import pl.dmq.peering.session.recovery.ReconnectChecklist.Step

/** The reconnect's own steps, in words. */
@Composable
internal fun ReconnectingSteps(checklist: ReconnectChecklist, attempt: Int, modifier: Modifier = Modifier) {
    StepChecklist(checklist.rows.map { ChecklistRow(title(it, attempt), it.state) }, capacity = 5, modifier)
}

@Composable
private fun title(row: ReconnectChecklist.Row, attempt: Int): String {
    val numbered = row.state == State.Current && attempt > 1
    return when (val step = row.step) {
        Step.LinkLost -> stringResource(R.string.reconnect_step_lost)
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
