package pl.dmq.peering.feature.agents

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/** The conversation itself without opening it: scrolled to its end and not answerable. */
@Composable
internal fun HistoryPeek(entry: HistoryEntry, port: AgentsPort, onDismiss: () -> Unit) {
    val peeks by port.peeks.collectAsState()
    val chats by port.chats.collectAsState()
    val action = entry.action
    val cliSessionID = (action as? HistoryAction.Resume)?.resumableID?.substringAfter(':')
    LaunchedEffect(cliSessionID) { cliSessionID?.let(port::peek) }
    val transcript: TranscriptState? = when (action) {
        is HistoryAction.Resume -> peeks[cliSessionID]
        is HistoryAction.OpenPaused -> chats.session(action.sessionID)?.transcript
    }
    Dialog(onDismissRequest = onDismiss) {
        Column(Modifier.fillMaxWidth().height(480.dp).clip(peeringShapes.large).background(PeeringColors.backdrop)) {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(entry.title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(entry.detail, style = PeeringText.caption.copy(fontSize = 11.sp, fontFamily = FontFamily.Monospace), color = PeeringColors.ink.copy(alpha = 0.5f))
            }
            HorizontalDivider(color = PeeringColors.hairline)
            val rows = transcript?.rows.orEmpty()
            if (rows.isEmpty()) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    val answered = transcript != null && (action is HistoryAction.Resume || transcript.lastIndex > 0)
                    Text(
                        stringResource(if (answered) R.string.hub_history_nothing else R.string.hub_history_loading),
                        style = PeeringText.footnote,
                        color = PeeringColors.ink.copy(alpha = 0.4f),
                    )
                }
            } else {
                PeekTranscript(transcript!!)
            }
        }
    }
}

@Composable
private fun PeekTranscript(transcript: TranscriptState) {
    val list = rememberLazyListState()
    var expanded by remember { mutableStateOf(emptySet<Long>()) }
    LaunchedEffect(transcript.rows.size) { list.scrollToItem(transcript.rows.lastIndex.coerceAtLeast(0)) }
    LazyColumn(Modifier.fillMaxSize(), state = list, contentPadding = PaddingValues(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        items(transcript.rows, key = { it.id }) { row ->
            TranscriptRowView(
                row,
                expanded = row.id in expanded,
                onToggleTool = { expanded = if (row.id in expanded) expanded - row.id else expanded + row.id },
                onAskAgain = null,
                onReview = null,
            )
        }
    }
}
