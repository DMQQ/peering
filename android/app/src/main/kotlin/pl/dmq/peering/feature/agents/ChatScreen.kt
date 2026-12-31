package pl.dmq.peering.feature.agents

import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.session.agent.ChatWatch
import android.app.Activity
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.session.agent.AgentChatPhase
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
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
import pl.dmq.peering.ui.kit.isShortScreen
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** One chat: the top bar, the conversation (or its loading and empty states), and the tray under it. */
@Composable
fun ChatScreen(
    chat: ChatPresenter,
    transcript: TranscriptPresenter,
    composer: ComposerPresenter,
    hints: ComposerHints?,
    templates: PromptTemplatesPresenter,
    chatGuide: HubGuidePresenter,
    port: AgentsPort,
    tabOrder: ChatTabOrder,
    onBackToList: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ui by chat.ui.collectAsState()
    val transcriptUi by transcript.ui.collectAsState()
    val saved by templates.templates.collectAsState()
    val chats by port.chats.collectAsState()
    var overlay by remember { mutableStateOf<ChatOverlay?>(null) }
    var openSubagent by remember { mutableStateOf<String?>(null) }
    var reviewingID by remember { mutableStateOf<String?>(null) }
    val focus = remember { FocusRequester() }
    var focusWanted by remember { mutableStateOf(false) }
    val previewFetch = remember(port.preview) { port.preview?.let(::previewFetchOf) }
    val asks = remember(transcriptUi.rows) { pendingApprovals(transcriptUi.rows) }
    val firstAsk = asks.firstOrNull()?.approvalID
    // The approval opens by itself when the agent asks, and again from a tool card's Review.
    LaunchedEffect(firstAsk) { reviewingID = firstAsk }
    val reviewed = asks.firstOrNull { it.approvalID == reviewingID }
    val showsComposer = ui.bottom == ChatBottom.COMPOSER && !(reviewed != null && isShortScreen())
    LeaveUnused(ui.sessionID, chat)
    LaunchedEffect(focusWanted, showsComposer) {
        if (focusWanted && showsComposer) {
            focus.requestFocus()
            focusWanted = false
        }
    }
    LaunchedEffect(composer) {
        composer.appCommands.collect { name ->
            overlay = when (name) {
                "usage" -> ChatOverlay.USAGE
                "model" -> ChatOverlay.MODEL
                else -> ChatOverlay.RENAME
            }
        }
    }
    fun send(text: String) {
        transcript.followLatest()
        chat.suggest(text)
    }
    val showSwitcher = { if (ui.openChats > 1) overlay = ChatOverlay.SWITCHER }
    val followUps = remember(transcriptUi.rows, transcriptUi.working) { AgentFollowUps.suggestions(transcriptUi.rows, transcriptUi.working) }
    val watchOnMac = LocalWatchOnMac.current
    val watchable = ChatWatch.isOffered(idle = chats.selected?.state == AgentSessionState.IDLE, rows = transcriptUi.rows)
    val watch = ui.sessionID?.takeIf { watchable }?.let { id -> watchOnMac?.let { { it(id) } } }
    val menu = ChatMenuActions(
        setModel = composer::setModel,
        typeModel = { overlay = ChatOverlay.MODEL },
        setMode = composer::setPermissionMode,
        usage = { overlay = ChatOverlay.USAGE },
        spendingCap = { overlay = ChatOverlay.SPENDING_CAP },
        changes = { overlay = ChatOverlay.CHANGES },
        preview = previewFetch?.let { { overlay = ChatOverlay.PREVIEW } },
        rename = { overlay = ChatOverlay.RENAME },
        end = { overlay = ChatOverlay.END },
    )
    val tray = TrayActions(
        watchOnMac = watch,
        followUp = { choice ->
            when (choice) {
                FollowUp.REVIEW_CHANGES -> overlay = ChatOverlay.CHANGES
                FollowUp.RUN_TESTS -> send(AgentFollowUps.RUN_TESTS_PROMPT)
                FollowUp.SUMMARIZE_CHANGES -> send(AgentFollowUps.SUMMARIZE_PROMPT)
            }
        },
        usage = { overlay = ChatOverlay.USAGE },
        continueChat = {
            chat.continueChat()
            focusWanted = true
        },
        newChat = { chat.continueInNewChat()?.let { composer.seedNextChat(ui.agentID, it) } },
    )

    Box(modifier.fillMaxSize()) {
        Column(modifier = Modifier.fillMaxSize().pinchesOut(showSwitcher)) {
            ChatTopBar(ui = ui, onBack = onBackToList, menu = menu, onShowChats = showSwitcher)
            Box(Modifier.weight(1f)) {
                when (ui.phase) {
                    AgentChatPhase.LOADING -> HistoryLoading()
                    AgentChatPhase.EMPTY -> EmptyChat(
                        ui = ui,
                        guide = chatGuide,
                        compact = WindowInsets.ime.getBottom(LocalDensity.current) > 0,
                        templates = saved.entries,
                        onSuggest = chat::suggest,
                        onSaveTemplate = templates::add,
                        onRemoveTemplate = templates::remove,
                    )
                    AgentChatPhase.CONVERSATION -> TranscriptList(
                        presenter = transcript,
                        onAskAgain = ::send,
                        onCite = {
                            composer.quote(it)
                            focusWanted = true
                        },
                        onUnqueue = { index -> ui.sessionID?.let { port.unqueue(it, index) } },
                        onReview = { reviewingID = it },
                        onOpenSubagent = { openSubagent = it },
                    )
                }
            }
            ApprovalSlot(port, ui.sessionID, reviewed, onDismiss = { reviewingID = null }) {
                Box(Modifier.swipesUp(showSwitcher)) {
                    ChatTray(port, chats.selected, ui, composer, hints, followUps, focus, tray)
                }
            }
        }
        if (overlay == ChatOverlay.CHANGES) ui.sessionID?.let { ChangesOverlay(port, it, onClose = { overlay = null }) }
        if (overlay == ChatOverlay.PREVIEW && previewFetch != null) PreviewScreen(previewFetch, onClose = { overlay = null })
    }
    ChatSheets(overlay, ui, chat, composer, port, tabOrder, show = { overlay = it }) {
        if (chat.end()) onBackToList()
    }
    openSubagent?.let { callID ->
        val subagents = remember(transcriptUi.rows) { SubagentView.of(transcriptUi.rows) }
        SubagentSheet(subagents, callID, onSelect = { openSubagent = it }, onDismiss = { openSubagent = null })
    }
}

/** A chat left before anything was said is closed; a rotation is not leaving. */
@Composable
private fun LeaveUnused(sessionID: String?, chat: ChatPresenter) {
    val activity = LocalContext.current as? Activity
    DisposableEffect(sessionID) {
        onDispose {
            if (sessionID != null && activity?.isChangingConfigurations != true) chat.leave(sessionID)
        }
    }
}

@Composable
private fun HistoryLoading() {
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically), horizontalAlignment = Alignment.CenterHorizontally) {
        CircularProgressIndicator(color = PeeringColors.ink.copy(alpha = 0.7f), strokeWidth = 2.dp)
        Text(stringResource(R.string.agents_history_loading), style = PeeringText.footnote, color = PeeringColors.ink.copy(alpha = 0.5f))
    }
}
