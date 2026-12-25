package pl.dmq.peering.feature.agents

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** One past or open-elsewhere conversation. A long press peeks at it; one a terminal may still have open asks first. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun HistoryTile(entry: HistoryEntry, onRun: (HistoryEntry) -> Unit, onPeek: (HistoryEntry) -> Unit, modifier: Modifier = Modifier) {
    var confirming by remember { mutableStateOf(false) }
    val action = entry.action
    HubTile(
        title = entry.title,
        modifier = modifier.combinedClickable(
            onClick = { if (action is HistoryAction.Resume && action.openElsewhere) confirming = true else onRun(entry) },
            onLongClick = { onPeek(entry) },
        ),
        mark = { Icon(AgentBrand.of(entry.agentID).icon(), contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.7f), modifier = Modifier.size(14.dp)) },
    ) {
        Column(Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                entry.detail,
                style = PeeringText.caption.copy(fontSize = 11.sp, fontFamily = FontFamily.Monospace),
                color = PeeringColors.ink.copy(alpha = 0.5f),
                maxLines = 1,
            )
            Text(entry.title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, maxLines = 5, overflow = TextOverflow.Ellipsis)
            Spacer(Modifier.weight(1f))
            Text(lastActivityLabel(entry.dateUnix), style = PeeringText.caption.copy(fontSize = 11.sp), color = PeeringColors.ink.copy(alpha = 0.45f))
        }
    }
    if (confirming) {
        PeeringAlert(
            title = stringResource(R.string.agents_open_elsewhere_title),
            message = stringResource(R.string.agents_open_elsewhere_message),
            confirm = stringResource(R.string.agents_continue_anyway),
            onConfirm = {
                confirming = false
                onRun(entry)
            },
            cancel = stringResource(R.string.agents_cancel),
            onCancel = { confirming = false },
        )
    }
}

/** The History card: how many conversations there are, and the newest few as lines. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun HistoryFolderTile(entries: List<HistoryEntry>, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val label = stringResource(R.string.hub_history_a11y, entries.size)
    HubTile(
        title = stringResource(R.string.agents_history_title),
        faceHeight = 168.dp,
        modifier = modifier.combinedClickable(onClick = onOpen).semantics(mergeDescendants = true) { contentDescription = label },
        mark = { Icon(AgentIcons.history, contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.7f), modifier = Modifier.size(14.dp)) },
    ) {
        Column(Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 18.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
            Text(
                "${entries.size}",
                style = PeeringText.footnoteMedium,
                color = PeeringColors.ink.copy(alpha = 0.85f),
                modifier = Modifier.clip(PillShape).background(PeeringColors.ink.copy(alpha = 0.12f)).padding(horizontal = 10.dp, vertical = 4.dp),
            )
            Spacer(Modifier.weight(1f))
            entries.take(4).forEach {
                Text(it.title, style = PeeringText.caption.copy(fontSize = 12.sp), color = PeeringColors.ink.copy(alpha = 0.6f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}
