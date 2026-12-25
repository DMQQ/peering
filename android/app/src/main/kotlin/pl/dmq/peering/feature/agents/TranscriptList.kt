package pl.dmq.peering.feature.agents

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.distinctUntilChanged
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.TypedReply
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/**
 * The selected chat's conversation, 10 apart. It follows new rows to the bottom until the user scrolls away from it.
 * Approvals are not rows here: the tool card they belong to says "Review" and the sheet carries the question.
 */
@Composable
fun TranscriptList(
    presenter: TranscriptPresenter,
    onAskAgain: (String) -> Unit,
    onCite: (String) -> Unit,
    onUnqueue: (Int) -> Unit,
    onReview: (String) -> Unit,
    onOpenSubagent: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ui by presenter.ui.collectAsState()
    val listState = rememberLazyListState()
    val rows = remember(ui.rows) { ui.rows.filter { it !is TranscriptRow.Approval } }
    // Tapped away until the turn ends.
    var hidesWorking by remember(ui.sessionID, ui.working) { mutableStateOf(false) }
    val showsWorking = ui.working && !hidesWorking
    val typing = rememberTypedReply(ui)
    val failure = if (ui.promptTooLong) stringResource(R.string.agents_prompt_too_long) else ui.failure
    val lastIndex = (if (ui.truncatedAtFront) 1 else 0) + rows.size + ui.queuedPrompts.size +
        (if (showsWorking) 1 else 0) + (if (failure != null) 1 else 0) - 1

    LaunchedEffect(lastIndex, ui.following) {
        if (ui.following && lastIndex >= 0) listState.animateScrollToItem(lastIndex)
    }
    LaunchedEffect(listState) {
        snapshotFlow { listState.isScrollInProgress }
            .distinctUntilChanged()
            .collect { scrolling -> if (!scrolling) presenter.onUserScrolled(atBottom = listState.isAtEnd()) }
    }

    LazyColumn(
        state = listState,
        modifier = modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (ui.truncatedAtFront) {
            item(key = "truncated") {
                Text(
                    stringResource(R.string.agents_history_truncated),
                    style = PeeringText.caption,
                    color = PeeringColors.ink.copy(alpha = 0.45f),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
        itemsIndexed(rows, key = { _, row -> row.id }) { _, row ->
            TranscriptRowView(
                row = row,
                expanded = row.id in ui.expandedToolIDs,
                onToggleTool = { presenter.toggleTool(row.id) },
                onAskAgain = onAskAgain,
                onCite = onCite,
                onReview = onReview,
                onOpenSubagent = onOpenSubagent,
                typed = typing?.takeIf { it.first == row.id }?.second,
                modifier = Modifier.animateItem(),
            )
        }
        itemsIndexed(ui.queuedPrompts, key = { index, _ -> "queued-$index" }) { index, text ->
            QueuedRow(text, position = index + 1, total = ui.queuedPrompts.size, onRemove = { onUnqueue(index) }, modifier = Modifier.animateItem())
        }
        if (showsWorking) item(key = "thinking") { ThinkingRow(onHide = { hidesWorking = true }) }
        if (failure != null) item(key = "failure") { FailureLine(failure) }
    }
}

/** Only the newest reply, and only one that arrived while this conversation was on screen and working. */
@Composable
private fun rememberTypedReply(ui: TranscriptUi): Pair<Long, TypedReply>? {
    val present = remember(ui.sessionID, ui.loadingHistory) {
        if (ui.loadingHistory) null else ui.rows.mapTo(HashSet()) { it.id }
    }
    val newest = ui.rows.lastOrNull { it is TranscriptRow.AssistantText }?.id
    if (!ui.writing || present == null || newest == null || newest in present) return null
    return newest to remember(ui.sessionID, newest) { TypedReply() }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun TranscriptRowView(
    row: TranscriptRow,
    expanded: Boolean,
    onToggleTool: () -> Unit,
    onAskAgain: ((String) -> Unit)?,
    onReview: ((String) -> Unit)?,
    onOpenSubagent: ((String) -> Unit)? = null,
    onCite: ((String) -> Unit)? = null,
    typed: TypedReply? = null,
    modifier: Modifier = Modifier,
) = Box(modifier) {
    when (row) {
        is TranscriptRow.User -> UserMessage(row.text, onAskAgain?.let { ask -> { ask(row.text) } }, onCite)
        is TranscriptRow.AssistantText -> Reply(row.text, onCite, typed)
        is TranscriptRow.Thinking -> ReasoningRow(row.text, expanded = expanded, onToggle = onToggleTool)
        is TranscriptRow.ToolCall -> ToolCallCard(row, expanded = expanded, onToggle = onToggleTool, onReview = onReview)
        is TranscriptRow.Plan -> PlanCard(row.steps)
        is TranscriptRow.Subagent -> SubagentStrip(row) { onOpenSubagent?.invoke(row.parentCallID) }
        is TranscriptRow.TurnSummary -> TurnSummaryPill(TurnSummaryUi.of(row.summary))
        is TranscriptRow.Notice -> NoticeLine(row.text)
        is TranscriptRow.Failure -> FailureLine(row.message)
        is TranscriptRow.Approval -> Unit
    }
}

/** The agent's words as markdown; a long press copies them. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Reply(text: String, onCite: ((String) -> Unit)?, typed: TypedReply?) {
    val clipboard = LocalClipboardManager.current
    var menuOpen by remember { mutableStateOf(false) }
    Box {
        val press = Modifier.combinedClickable(onClick = { menuOpen = true }, onLongClick = { menuOpen = true })
        if (typed != null) TypedReplyText(text, typed, press) else MarkdownText(text, press)
        PeeringMenu(menuOpen, { menuOpen = false }) {
            PeeringMenuItem(stringResource(R.string.agents_copy), icon = AppIcons.copy, onClick = {
                menuOpen = false
                clipboard.setText(AnnotatedString(text))
            })
            if (onCite != null) {
                PeeringMenuItem(stringResource(R.string.agents_cite), icon = AgentIcons.quote, onClick = {
                    menuOpen = false
                    onCite(text)
                })
            }
        }
    }
}

private fun LazyListState.isAtEnd(): Boolean {
    val info = layoutInfo
    val lastVisible = info.visibleItemsInfo.lastOrNull()?.index ?: return true
    return lastVisible >= info.totalItemsCount - 1
}
