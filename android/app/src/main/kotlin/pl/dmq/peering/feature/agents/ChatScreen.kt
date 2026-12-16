package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.material3.CircularProgressIndicator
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.changes.ChangesOverlay
import pl.dmq.peering.feature.agents.preview.previewFetchOf
import pl.dmq.peering.feature.agents.preview.PreviewScreen
import pl.dmq.peering.session.agent.AgentFollowUps
import pl.dmq.peering.session.agent.FollowUp
import pl.dmq.peering.session.agent.pendingApprovals
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/**
 * One chat: the top bar, the conversation (or its loading and empty states), and the options chips over the composer.
 * The approval sheet opens by itself when the agent asks, and again from a tool card's Review.
 */
@Composable
fun ChatScreen(
    chat: ChatPresenter,
    transcript: TranscriptPresenter,
    composer: ComposerPresenter,
    hints: ComposerHints?,
    templates: PromptTemplatesPresenter,
    port: AgentsPort,
    tabOrder: ChatTabOrder,
    onBackToList: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ui by chat.ui.collectAsState()
    val transcriptUi by transcript.ui.collectAsState()
    val composerUi by composer.ui.collectAsState()
    val saved by templates.templates.collectAsState()
    var showingUsage by remember { mutableStateOf(false) }
    var showingChanges by remember { mutableStateOf(false) }
    var showingPreview by remember { mutableStateOf(false) }
    val previewFetch = remember(port.preview) { port.preview?.let(::previewFetchOf) }
    var renaming by remember { mutableStateOf(false) }
    var typingModel by remember { mutableStateOf(false) }
    var openSubagent by remember { mutableStateOf<String?>(null) }
    val chatState by port.chats.collectAsState()
    val savedOrder by tabOrder.order.collectAsState()
    val tabs = remember(chatState, savedOrder) { ChatTab.of(chatState, savedOrder) }
    var switching by remember { mutableStateOf(false) }
    var afterSelect by remember { mutableStateOf<Pair<String, ChatTabAction>?>(null) }
    var confirmingClose by remember { mutableStateOf(false) }
    val pending = remember(transcriptUi.rows) { pendingApprovals(transcriptUi.rows) }
    var reviewingID by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(pending.firstOrNull()?.approvalID) { reviewingID = pending.firstOrNull()?.approvalID }
    LaunchedEffect(ui.sessionID, afterSelect) {
        val (id, action) = afterSelect ?: return@LaunchedEffect
        if (id != ui.sessionID) return@LaunchedEffect
        afterSelect = null
        when (action) {
            ChatTabAction.RENAME -> renaming = true
            ChatTabAction.CLOSE -> confirmingClose = true
        }
    }
    LaunchedEffect(composer) {
        composer.appCommands.collect { name ->
            when (name) {
                "usage" -> showingUsage = true
                "model" -> typingModel = true
                else -> renaming = true
            }
        }
    }

    Box(modifier.fillMaxSize()) {
        Column(modifier = Modifier.fillMaxSize()) {
            ChatTopBar(
                ui = ui,
                onBack = onBackToList,
                onShowUsage = { showingUsage = true },
                onShowChanges = { showingChanges = true },
                onShowPreview = previewFetch?.let { { showingPreview = true } },
                onRename = { renaming = true },
                onPause = { if (chat.pause()) onBackToList() },
                onClose = { confirmingClose = true },
                onShowChats = if (tabs.isEmpty()) null else ({ switching = true }),
            )
            ChatTabStrip(
                tabs,
                onSelect = port::select,
                onRename = { id -> afterSelect = id to ChatTabAction.RENAME; port.select(id) },
                onClose = { id -> afterSelect = id to ChatTabAction.CLOSE; port.select(id) },
            )
            Box(Modifier.weight(1f)) {
                when {
                    transcriptUi.loadingHistory && transcriptUi.rows.isEmpty() -> HistoryLoading()
                    ui.showEmptyState -> EmptyChat(
                        ui = ui,
                        templates = saved.entries,
                        onSuggest = chat::suggest,
                        onSaveTemplate = templates::add,
                        onRemoveTemplate = templates::remove,
                    )
                    else -> TranscriptList(
                        presenter = transcript,
                        onAskAgain = {
                            transcript.followLatest()
                            chat.suggest(it)
                        },
                        onReview = { reviewingID = it },
                        onOpenSubagent = { openSubagent = it },
                    )
                }
            }
            val followUps = remember(transcriptUi.rows, transcriptUi.working, composerUi.text.isEmpty()) {
                if (composerUi.text.isEmpty()) AgentFollowUps.suggestions(transcriptUi.rows, transcriptUi.working) else emptyList()
            }
            if (followUps.isNotEmpty()) {
                FollowUpBar(followUps, onChoose = { choice ->
                    when (choice) {
                        FollowUp.REVIEW_CHANGES -> showingChanges = true
                        FollowUp.RUN_TESTS -> followUp(transcript, chat, AgentFollowUps.RUN_TESTS_PROMPT)
                        FollowUp.SUMMARIZE_CHANGES -> followUp(transcript, chat, AgentFollowUps.SUMMARIZE_PROMPT)
                    }
                })
            }
            Composer(composer, ui.chip, hints, onShowUsage = { showingUsage = true }, onCustomModel = { typingModel = true }, modifier = Modifier.navigationBarsPadding().imePadding())
        }
        if (showingChanges) ui.sessionID?.let { ChangesOverlay(port, it, onClose = { showingChanges = false }) }
        if (showingPreview && previewFetch != null) PreviewScreen(previewFetch, onClose = { showingPreview = false })
    }
    if (switching) {
        val cards = remember(chatState, savedOrder) { SwitcherCard.of(chatState, savedOrder) }
        ChatSwitcherSheet(
            cards = cards,
            onOpen = {
                port.select(it)
                switching = false
            },
            onRename = {
                afterSelect = it to ChatTabAction.RENAME
                port.select(it)
                switching = false
            },
            onClose = {
                afterSelect = it to ChatTabAction.CLOSE
                port.select(it)
                switching = false
            },
            onReordered = tabOrder::remember,
            onDismiss = { switching = false },
        )
    }
    if (showingUsage) UsageSheet(usage = ui.usage, agentName = ui.agentName, onDismiss = { showingUsage = false })
    pending.firstOrNull { it.approvalID == reviewingID }?.let { approval ->
        ui.sessionID?.let { sessionID ->
            ApprovalSheet(port, sessionID, approval, onDismiss = { reviewingID = null })
        }
    }
    openSubagent?.let { callID ->
        val subagents = remember(transcriptUi.rows) { SubagentView.of(transcriptUi.rows) }
        SubagentSheet(subagents, callID, onSelect = { openSubagent = it }, onDismiss = { openSubagent = null })
    }
    if (typingModel) {
        CustomModelDialog(composerUi.model.orEmpty(), onUse = { composer.setModel(it.ifBlank { null }) }, onDismiss = { typingModel = false })
    }
    if (renaming) {
        RenameDialog(
            initial = ui.title,
            onSave = {
                chat.rename(it)
                renaming = false
            },
            onDismiss = { renaming = false },
        )
    }
    if (confirmingClose) {
        PeeringAlert(
            title = stringResource(R.string.agents_close_title, ui.title),
            message = stringResource(R.string.agents_close_message),
            confirm = stringResource(R.string.agents_end_chat),
            onConfirm = {
                confirmingClose = false
                chat.close()
                onBackToList()
            },
            cancel = stringResource(R.string.agents_cancel),
            onCancel = { confirmingClose = false },
            destructive = true,
        )
    }
}


@Composable
private fun HistoryLoading() {
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically), horizontalAlignment = Alignment.CenterHorizontally) {
        CircularProgressIndicator(color = PeeringColors.ink.copy(alpha = 0.7f), strokeWidth = 2.dp)
        Text(stringResource(R.string.agents_history_loading), style = PeeringText.footnote, color = PeeringColors.ink.copy(alpha = 0.5f))
    }
}

private fun followUp(transcript: TranscriptPresenter, chat: ChatPresenter, prompt: String) {
    transcript.followLatest()
    chat.suggest(prompt)
}

private enum class ChatTabAction { RENAME, CLOSE }
