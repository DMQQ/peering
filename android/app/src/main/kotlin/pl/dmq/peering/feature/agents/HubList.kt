package pl.dmq.peering.feature.agents

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import pl.dmq.peering.feature.remote.belowHubSwitcher
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import kotlinx.coroutines.launch
import kotlinx.coroutines.delay
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.foundation.layout.Spacer
import pl.dmq.peering.feature.agents.review.ReviewInbox
import pl.dmq.peering.session.agent.AgentTabOrder
import pl.dmq.peering.feature.agents.review.ToReviewCard
import pl.dmq.peering.feature.agents.routines.RoutinesEntry
import pl.dmq.peering.ui.kit.listItemMotion
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.EmptyState
import pl.dmq.peering.ui.theme.IconTile
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.SectionLabel

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun HubList(
    ui: HubUi,
    presenter: AgentsHubPresenter,
    guide: HubGuidePresenter,
    review: ReviewInbox,
    port: AgentsPort,
    onOpenReview: () -> Unit,
    routinesCount: Int?,
    onOpenRoutines: (() -> Unit)?,
    onEnd: (SessionCard) -> Unit,
    onRename: (SessionCard) -> Unit,
    onSessionOpened: () -> Unit,
    onChatStarted: () -> Unit,
    tabOrder: ChatTabOrder,
) {
    val detail = hubDetail(ui)
    val savedOrder by tabOrder.order.collectAsState()
    val sessions = remember(ui.sessions, savedOrder) { orderedLike(ui.sessions, savedOrder) }
    val history = remember(ui.history, ui.resumable) { HubHistory.entries(ui) }
    val elsewhere = remember(ui.resumable) { HubHistory.activeOnComputer(ui) }
    val run = remember(presenter, onSessionOpened, onChatStarted) { historyRunner(presenter, onSessionOpened, onChatStarted) }
    var showingHistory by remember { mutableStateOf(false) }
    var peeked by remember { mutableStateOf<HistoryEntry?>(null) }
    var refreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val actions = chatTileActions(presenter, onRename, onEnd, onSessionOpened, onChatStarted)
    val bottom = (if (ui.agents.isEmpty()) 28.dp else HubDockMetrics.clearance) +
        WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    PullToRefreshBox(
        isRefreshing = refreshing,
        onRefresh = {
            refreshing = true
            presenter.refresh()
            review.refresh()
            scope.launch {
                delay(REFRESH_MILLIS)
                refreshing = false
            }
        },
        modifier = Modifier.fillMaxSize().belowHubSwitcher(),
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = bottom),
        ) {
            item(key = "heading") { HubHeading(detail, showsHelp = guide.offersHelp, onHelp = guide::reopen) }
            if (guide.visible) item(key = "guide") { HubGuideCard(onDismiss = guide::dismiss) }
            item(key = "to-review") {
                val queue by review.queue.collectAsState()
                ToReviewCard(queue, onOpenReview, listItemMotion())
            }
            if (sessions.isNotEmpty()) {
                section(key = "chats", label = R.string.agents_chats_title, icon = AgentIcons.chats) {
                    item(key = "chat-grid") { HubChatGrid(sessions, actions, onReordered = tabOrder::remember) }
                }
            }
            if (elsewhere.isNotEmpty()) {
                section(key = "elsewhere", label = R.string.agents_active_on_computer, icon = AppIcons.computer) {
                    items(elsewhere.chunked(2), key = { it.first().id }) { pair ->
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            pair.forEach { HistoryTile(it, run, { entry -> peeked = entry }, Modifier.weight(1f)) }
                            if (pair.size == 1) Spacer(Modifier.weight(1f))
                        }
                    }
                }
            }
            notice(ui, hasChats = ui.sessions.isNotEmpty() || history.isNotEmpty() || elsewhere.isNotEmpty())
            if (history.isNotEmpty()) {
                section(key = "history", label = R.string.agents_history_title, icon = AgentIcons.history) {
                    item(key = "history-card") {
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            HistoryFolderTile(history, onOpen = { showingHistory = true }, modifier = Modifier.weight(1f))
                            Spacer(Modifier.weight(1f))
                        }
                    }
                }
            } else if (!ui.loading && ui.agents.isNotEmpty() && elsewhere.isEmpty() && ui.resumable.isEmpty()) {
                item(key = "no-history") {
                    Text(stringResource(R.string.hub_history_empty), style = PeeringText.footnote, color = PeeringColors.muted, modifier = Modifier.padding(top = 20.dp))
                }
            }
            if (onOpenRoutines != null) item(key = "routines") { RoutinesEntry(routinesCount, onOpenRoutines, Modifier.padding(top = 20.dp)) }
        }
    }
    if (showingHistory) HistorySheet(history, run, onPeek = { peeked = it }, onDismiss = { showingHistory = false })
    peeked?.let { HistoryPeek(it, port, onDismiss = { peeked = null }) }
}

private const val REFRESH_MILLIS = 700L

private fun chatTileActions(
    presenter: AgentsHubPresenter,
    onRename: (SessionCard) -> Unit,
    onEnd: (SessionCard) -> Unit,
    onSessionOpened: () -> Unit,
    onChatStarted: () -> Unit,
) = ChatTileActions(
    onOpen = {
        presenter.openSession(it.id)
        onSessionOpened()
    },
    onNewChatHere = {
        presenter.newChatHere(it.id)
        onChatStarted()
    },
    onRename = onRename,
    onEnd = onEnd,
)

/** The open chats in the order the switcher grid and the tab strip keep them in, so a drag there shows here too. */
internal fun orderedLike(sessions: List<SessionCard>, order: List<String>): List<SessionCard> {
    val byID = sessions.associateBy { it.id }
    return AgentTabOrder.applied(order, sessions.map { it.id }).mapNotNull(byID::get)
}

@Composable
private fun hubDetail(ui: HubUi): String {
    val open = ui.sessions.count { it.state != SessionCardState.ENDED && it.state != SessionCardState.FAILED }
    return if (open > 0) {
        pluralStringResource(R.plurals.agents_open_on_computer, open, open)
    } else {
        stringResource(R.string.agents_detail_idle)
    }
}

private fun historyRunner(
    presenter: AgentsHubPresenter,
    onSessionOpened: () -> Unit,
    onChatStarted: () -> Unit,
): (HistoryEntry) -> Unit = { entry ->
    when (val action = entry.action) {
        is HistoryAction.OpenPaused -> {
            presenter.openSession(action.sessionID)
            onSessionOpened()
        }
        is HistoryAction.Resume -> if (presenter.resume(action.resumableID, anyway = action.openElsewhere)) onChatStarted()
    }
}

private fun LazyListScope.section(key: String, label: Int, icon: ImageVector, content: LazyListScope.() -> Unit) {
    item(key = "$key-label") { SectionLabel(stringResource(label), icon, modifier = Modifier.padding(top = 12.dp)) }
    content()
}

private fun LazyListScope.notice(ui: HubUi, hasChats: Boolean) {
    when {
        ui.agents.isEmpty() -> item(key = "no-agents") { NoAgentsNotice() }
        hasChats -> Unit
        ui.loading -> item(key = "loading") { HubLoadingRows() }
        else -> item(key = "empty") { AgentEmptyState() }
    }
}

@Composable
private fun NoAgentsNotice() {
    Row(
        modifier = Modifier.fillMaxWidth().padding(top = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconTile(AppIcons.sparkles)
        Text(stringResource(R.string.agents_none_found), style = PeeringText.caption, color = PeeringColors.muted, modifier = Modifier.weight(1f))
    }
}

@Composable
private fun AgentEmptyState() {
    EmptyState(
        icon = null,
        title = stringResource(R.string.agents_empty_title),
        body = stringResource(R.string.agents_empty_hub_body),
        mascot = true,
        modifier = Modifier.padding(top = 40.dp),
    )
}
