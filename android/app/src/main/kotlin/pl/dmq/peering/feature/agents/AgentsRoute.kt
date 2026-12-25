package pl.dmq.peering.feature.agents

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import pl.dmq.peering.feature.agents.attach.AttachmentSender
import pl.dmq.peering.feature.agents.changes.ChangesOverlay
import pl.dmq.peering.feature.agents.review.LocalReviewShelf
import pl.dmq.peering.feature.agents.review.ReviewInbox
import pl.dmq.peering.feature.agents.review.ReviewedToggle
import pl.dmq.peering.feature.agents.review.ReviewShelf
import pl.dmq.peering.feature.agents.review.ReviewScreen
import pl.dmq.peering.feature.agents.routines.RoutinesPresenter
import pl.dmq.peering.feature.agents.routines.RoutinesScreen
import pl.dmq.peering.feature.remote.HubTab
import pl.dmq.peering.feature.remote.ReportHubPage
import pl.dmq.peering.session.agent.DirectoryLister
import pl.dmq.peering.session.agent.changes.ReviewMarkStore
import pl.dmq.peering.session.agent.PromptTemplateStore
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.ui.kit.rememberWidthClass
import pl.dmq.peering.session.ports.KeyValueStore

private const val CHAT_GUIDE_KEY = "Peering.chatGuideSeen"

/**
 * The agents feature as one screen: the hub of chats, and the chat open on it. Everything the screens need arrives
 * through [port].
 */
@Composable
fun AgentsRoute(
    port: AgentsPort,
    recents: FolderRecents,
    tabOrder: ChatTabOrder,
    declaredAgentIDs: List<String>,
    draftStore: ComposerDraftStore,
    guideStore: KeyValueStore,
    clock: Clock,
    attachments: AttachmentSender?,
    modifier: Modifier = Modifier,
    openSelected: Boolean = false,
    onOpenedSelected: (() -> Unit)? = null,
) {
    val scope = rememberCoroutineScope()
    val folders = remember(port) { FolderPicker(port::browse, scope) }
    val hub = remember(port, declaredAgentIDs) {
        AgentsHubPresenter(port, declaredAgentIDs, folders, recents, clock, scope)
    }
    val guide = remember(guideStore) { HubGuidePresenter(guideStore) }
    val chat = remember(port) { ChatPresenter(port, scope) }
    val chatGuide = remember(guideStore) { HubGuidePresenter(guideStore, CHAT_GUIDE_KEY) }
    val templates = remember(guideStore) { PromptTemplatesPresenter(PromptTemplateStore(guideStore)) }
    val transcript = remember(port) { TranscriptPresenter(port.chats, scope) }
    val composer = remember(port, attachments) {
        ComposerPresenter(port, draftStore, port.chats, scope, attachments)
    }
    val lister = remember(port) { DirectoryLister(port::browse, scope, System::currentTimeMillis) }
    val hints = remember(composer, lister) { ComposerHints(composer.ui, lister, scope) }
    val shelf = remember(guideStore) { ReviewShelf(guideStore) }
    val review = remember(port, guideStore) { ReviewInbox(port, ReviewMarkStore(guideStore), scope, shelf, System::currentTimeMillis) }
    val routines = remember(port, declaredAgentIDs) { RoutinesPresenter(port, declaredAgentIDs, folders, recents, scope) }
    val routineList by port.routines.collectAsState()
    var reviewing by remember { mutableStateOf(false) }
    var routining by remember { mutableStateOf(false) }
    var reviewedFile by remember { mutableStateOf<Pair<String, String>?>(null) }
    val chatState by port.chats.collectAsState()
    val hubUi by hub.ui.collectAsState()
    var showingChat by remember { mutableStateOf(false) }
    var sessionsBeforeStart by remember { mutableStateOf<Set<String>?>(null) }
    LaunchedEffect(chatState.sessions, sessionsBeforeStart) {
        val before = sessionsBeforeStart ?: return@LaunchedEffect
        if (chatState.sessions.any { it.id !in before }) {
            sessionsBeforeStart = null
            showingChat = true
        }
    }

    LaunchedEffect(port) { if (port.routinesOffered) port.listRoutines() }
    LaunchedEffect(openSelected) {
        if (!openSelected) return@LaunchedEffect
        showingChat = true
        reviewing = false
        routining = false
        reviewedFile = null
        onOpenedSelected?.invoke()
    }

    LaunchedEffect(folders) {
        port.browseEvents.collect {
            folders.onEvent(it)
            lister.onEvent(it)
        }
    }

    val twoPane = rememberWidthClass().twoPane
    CompositionLocalProvider(LocalReviewShelf provides shelf) {
        Surface(modifier = modifier, color = MaterialTheme.colorScheme.background) {
            val chatOpen = showingChat && chatState.selected != null
            ReportHubPage(HubTab.AGENTS, atRoot = !chatOpen && !reviewing && !routining && hubUi.newChat !is NewChatStep.ChoosingFolder)
            BackHandler(enabled = chatOpen && !twoPane) { showingChat = false }
            Box(Modifier.fillMaxSize()) {
                AgentsPanes(
                    twoPane = twoPane,
                    chatOpen = chatOpen,
                    hub = {
                        HubScreen(
                            presenter = hub,
                            port = port,
                            guide = guide,
                            review = review,
                            onOpenReview = { reviewing = true },
                            routinesCount = routineList?.size,
                            onOpenRoutines = if (port.routinesOffered) ({ routining = true }) else null,
                            folders = folders,
                            onSessionOpened = { showingChat = true },
                            tabOrder = tabOrder,
                            onChatStarted = { sessionsBeforeStart = chatState.sessions.map { it.id }.toSet() },
                        )
                    },
                    chat = {
                        ChatScreen(
                            chat = chat,
                            transcript = transcript,
                            composer = composer,
                            hints = hints,
                            templates = templates,
                            chatGuide = chatGuide,
                            port = port,
                            tabOrder = tabOrder,
                            onBackToList = { showingChat = false },
                        )
                    },
                )
                if (reviewing) {
                    ReviewScreen(review, onOpenFile = { chat, path -> reviewedFile = chat to path }, onClose = { reviewing = false })
                }
                if (routining) RoutinesScreen(routines, folders, onClose = { routining = false })
                reviewedFile?.let { (chatId, path) ->
                    ChangesOverlay(
                        port,
                        chatId,
                        onClose = { reviewedFile = null },
                        initialPath = path,
                        fileAction = { open -> ReviewedToggle(review, chatId, open) },
                    )
                }
            }
        }
    }
}
