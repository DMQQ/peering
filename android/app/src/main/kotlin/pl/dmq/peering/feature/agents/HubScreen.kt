package pl.dmq.peering.feature.agents

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.review.ReviewInbox
import pl.dmq.peering.ui.kit.DepthTransition
import pl.dmq.peering.ui.kit.PeeringAlert

/** The Agents page: the chats on the computer, the conversations it holds, and the + that starts a new one. */
@Composable
fun HubScreen(
    presenter: AgentsHubPresenter,
    folders: FolderPicker,
    guide: HubGuidePresenter,
    review: ReviewInbox,
    port: AgentsPort,
    onOpenReview: () -> Unit,
    routinesCount: Int?,
    onOpenRoutines: (() -> Unit)?,
    onSessionOpened: () -> Unit,
    onChatStarted: () -> Unit,
    tabOrder: ChatTabOrder,
    modifier: Modifier = Modifier,
) {
    val ui by presenter.ui.collectAsState()
    LaunchedEffect(presenter) { presenter.refresh() }
    LaunchedEffect(review) { review.onHubAppeared() }
    val choosingFolder = ui.newChat is NewChatStep.ChoosingFolder
    BackHandler(enabled = choosingFolder, onBack = presenter::cancelNewChat)
    DepthTransition(state = choosingFolder, depth = { if (it) 1 else 0 }, modifier = modifier, label = "hubFolder") { folderPage ->
        if (folderPage) {
            FolderPage(
                folders = folders,
                recentFolders = ui.recentFolders,
                onUseFolder = { if (presenter.startInChosenFolder()) onChatStarted() },
                onUseRecent = { if (presenter.startInRecentFolder(it)) onChatStarted() },
                onBack = presenter::cancelNewChat,
            )
        } else {
            HubBody(ui, presenter, guide, review, port, onOpenReview, routinesCount, onOpenRoutines, onSessionOpened, onChatStarted, tabOrder)
        }
    }
}

@Composable
private fun HubBody(
    ui: HubUi,
    presenter: AgentsHubPresenter,
    guide: HubGuidePresenter,
    review: ReviewInbox,
    port: AgentsPort,
    onOpenReview: () -> Unit,
    routinesCount: Int?,
    onOpenRoutines: (() -> Unit)?,
    onSessionOpened: () -> Unit,
    onChatStarted: () -> Unit,
    tabOrder: ChatTabOrder,
) {
    val board = remember { SlidePick() }
    var closing by remember { mutableStateOf<SessionCard?>(null) }
    var renaming by remember { mutableStateOf<SessionCard?>(null) }
    Box(Modifier.fillMaxSize()) {
        HubList(
            ui = ui,
            presenter = presenter,
            guide = guide,
            review = review,
            port = port,
            onOpenReview = onOpenReview,
            routinesCount = routinesCount,
            onOpenRoutines = onOpenRoutines,
            onEnd = { closing = it },
            onRename = { renaming = it },
            onSessionOpened = onSessionOpened,
            onChatStarted = onChatStarted,
            tabOrder = tabOrder,
        )
        val choosingAgent = ui.newChat == NewChatStep.ChoosingAgent
        // The list opens over the button, whose tighter corner would show past the card's.
        val addAlpha by animateFloatAsState(if (choosingAgent) 0f else 1f, label = "add")
        if (ui.agents.isNotEmpty()) {
            HubAddButton(
                picksOnHold = ui.agents.size > 1,
                board = board,
                onOpen = presenter::beginNewChat,
                onPick = presenter::chooseAgent,
                modifier = Modifier.align(Alignment.BottomEnd).alpha(addAlpha),
            )
        }
        HubGuideOverlay(guide) { close -> HubGuideCard(onDismiss = close) }
        if (choosingAgent) BackHandler(onBack = presenter::cancelNewChat)
        AgentPicker(choosingAgent, ui.agents, ui.agentUsage, board, presenter::chooseAgent, presenter::cancelNewChat)
    }
    renaming?.let { card -> RenamePrompt(card, presenter, onDone = { renaming = null }) }
    closing?.let { card -> ClosePrompt(card, presenter, onDone = { closing = null }) }
}

@Composable
private fun RenamePrompt(card: SessionCard, presenter: AgentsHubPresenter, onDone: () -> Unit) {
    RenameDialog(
        initial = card.title,
        onSave = {
            presenter.renameSession(card.id, it)
            onDone()
        },
        onDismiss = onDone,
    )
}

@Composable
private fun ClosePrompt(card: SessionCard, presenter: AgentsHubPresenter, onDone: () -> Unit) {
    PeeringAlert(
        title = stringResource(R.string.agents_close_title, card.title),
        message = stringResource(R.string.agents_close_message),
        confirm = stringResource(R.string.agents_end_chat),
        onConfirm = {
            presenter.endSession(card.id)
            onDone()
        },
        cancel = stringResource(R.string.agents_cancel),
        onCancel = onDone,
        destructive = true,
    )
}
