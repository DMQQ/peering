package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.twoDecimals
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

@Composable
fun NoticeLine(text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(AgentIcons.info, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.5f), modifier = Modifier.size(13.dp))
        Text(text, style = PeeringText.footnote, color = PeeringColors.ink.copy(alpha = 0.5f))
    }
}

@Composable
fun FailureLine(text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(AppIcons.warning, contentDescription = null, tint = PeeringColors.danger, modifier = Modifier.size(13.dp))
        Text(text, style = PeeringText.footnote, color = PeeringColors.danger)
    }
}

/** What the turn cost, in monospace and quiet: Stopped or Failed first, then cost, tokens and time. */
@Composable
fun TurnSummaryPill(summary: TurnSummaryUi) {
    val parts = buildList {
        when (summary.status) {
            TurnStatus.STOPPED -> add(stringResource(R.string.agents_turn_stopped))
            TurnStatus.FAILED -> add(stringResource(R.string.agents_turn_failed))
            TurnStatus.DONE -> Unit
        }
        summary.costUSD?.let { add(stringResource(R.string.agents_turn_cost, twoDecimals(it))) }
        val input = summary.inputTokens
        val output = summary.outputTokens
        if (input != null && output != null) add(stringResource(R.string.agents_turn_tokens, input, output))
        summary.durationSeconds?.let { add(stringResource(R.string.agents_turn_duration, it)) }
    }
    if (parts.isEmpty()) return
    Text(
        parts.joinToString("  "),
        style = PeeringText.caption2Monospaced,
        color = if (summary.status == TurnStatus.FAILED) PeeringColors.danger else PeeringColors.ink.copy(alpha = 0.45f),
        modifier = Modifier.padding(top = 2.dp),
    )
}

/** A small Material progress ring, then the word, while the agent works. The ring exists only while this row does. */
@Composable
fun ThinkingRow(onHide: (() -> Unit)? = null) {
    val hide = stringResource(R.string.agents_working_hide)
    val label = stringResource(R.string.agents_state_working)
    Row(
        modifier = Modifier.fillMaxWidth().then(if (onHide == null) Modifier else Modifier.clickable(onClickLabel = hide, onClick = onHide)).padding(vertical = 4.dp).semantics { contentDescription = label },
        horizontalArrangement = Arrangement.spacedBy(9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        PeeringSpinner(size = 14.dp, color = PeeringColors.ink.copy(alpha = 0.6f))
        Text(label, style = PeeringText.footnote, color = PeeringColors.ink.copy(alpha = 0.5f))
    }
}

