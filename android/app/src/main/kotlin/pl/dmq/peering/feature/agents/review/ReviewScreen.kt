package pl.dmq.peering.feature.agents.review

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.changes.DiffCounts
import pl.dmq.peering.session.agent.changes.ReviewFilter
import pl.dmq.peering.session.agent.changes.ReviewGroup
import pl.dmq.peering.session.agent.changes.ReviewQueue
import pl.dmq.peering.session.agent.changes.ReviewRejection
import pl.dmq.peering.session.agent.changes.ReviewSendPlan
import pl.dmq.peering.session.agent.changes.ReviewTarget
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/**
 * Every changed file in every open chat, grouped by chat. A file's box selects it, to send back or mark reviewed; a tap
 * on the rest opens the chat's Changes screen on that file.
 */
@Composable
fun ReviewScreen(inbox: ReviewInbox, onOpenFile: (chatId: String, path: String) -> Unit, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val queue by inbox.queue.collectAsState()
    val filter by inbox.shelf.filter.collectAsState()
    val comments by inbox.shelf.comments.collectAsState()
    val words = reviewPromptWords()
    var search by remember { mutableStateOf("") }
    var selection by remember { mutableStateOf(emptySet<ReviewTarget>()) }
    var filtering by remember { mutableStateOf(false) }
    var rejecting by remember { mutableStateOf(false) }
    val groups = queue.visible.map { group -> group.copy(files = group.files.filter { ReviewFilter.matches(it.path, search) }) }
    val selectable = groups.filter { it.status == ReviewGroup.Status.CURRENT }
        .flatMap { group -> group.files.map { ReviewTarget(group.chatId, it.path) } }
        .toSet()
    LaunchedEffect(inbox) { inbox.refresh() }
    LaunchedEffect(selectable) { selection = selection intersect selectable }
    BackHandler(onBack = onClose)
    Surface(modifier.fillMaxSize(), color = PeeringColors.backdrop) {
        Column(Modifier.fillMaxSize().imePadding()) {
            TopBar(onClose, inbox::refresh)
            LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 28.dp)) {
                item(key = "summary") {
                    Summary(queue, selectable, selection) { selection = it }
                }
                if (queue.hiddenFileCount > 0) item(key = "hidden") { HiddenByFiltersRow(queue.hiddenFileCount) { filtering = true } }
                if (groups.isEmpty()) {
                    item(key = "empty") {
                        Text(stringResource(R.string.rv_nothing_waiting), style = PeeringText.subheadline, color = PeeringColors.muted, modifier = Modifier.padding(top = 40.dp))
                    }
                }
                groups.forEach { group ->
                    val written = comments[group.chatId].orEmpty()
                    item(key = "head-${group.chatId}") {
                        GroupHeader(group, written.size) {
                            inbox.send(ReviewSendPlan.of(inbox.chatsWithComments().filter { it.id == group.chatId }, words))
                        }
                    }
                    items(group.files, key = { "${group.chatId}:${it.path}" }) { entry ->
                        val target = ReviewTarget(group.chatId, entry.path)
                        ReviewFileRow(
                            entry,
                            comments = written.count { it.path == entry.path },
                            selected = target in selection,
                            dim = if (group.status == ReviewGroup.Status.UNREACHABLE) 0.55f else 1f,
                            onSelect = { selection = if (target in selection) selection - target else selection + target },
                            onOpen = { onOpenFile(group.chatId, entry.path) },
                        )
                    }
                }
            }
            Column(Modifier.fillMaxWidth().navigationBarsPadding()) {
                SendAllButton(inbox, comments.values.sumOf { it.size })
                if (selection.isEmpty()) {
                    ReviewSearchBar(search, { search = it }, !filter.isDefaultIgnoringAgentRule, onFilters = { filtering = true })
                } else {
                    ReviewActionBar(
                        selection.size,
                        onClear = { selection = emptySet() },
                        onReject = { rejecting = true },
                        onReviewed = {
                            inbox.setReviewed(selection)
                            selection = emptySet()
                        },
                    )
                }
            }
        }
    }
    if (filtering) FilterSheet(filter, inbox.shelf::setFilter, onDismiss = { filtering = false })
    if (rejecting) {
        val rejection = reviewRejectionWords()
        RejectSheet(
            ReviewRejection.of(inbox.chatsWithComments(), selection, "", rejection),
            onSend = { reason ->
                inbox.send(ReviewRejection.of(inbox.chatsWithComments(), selection, reason, rejection))
                selection = emptySet()
                rejecting = false
            },
            onDismiss = { rejecting = false },
        )
    }
}

@Composable
private fun TopBar(onClose: () -> Unit, onRefresh: () -> Unit) {
    Row(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onClose) {
            Icon(AppIcons.close, contentDescription = stringResource(R.string.changes_close), tint = PeeringColors.ink)
        }
        Text(stringResource(R.string.review_title), style = PeeringText.headline, color = PeeringColors.ink, modifier = Modifier.weight(1f))
        IconButton(onClick = onRefresh) {
            Icon(AppIcons.refresh, contentDescription = stringResource(R.string.changes_refresh), tint = PeeringColors.ink)
        }
    }
}

@Composable
private fun Summary(queue: ReviewQueue, selectable: Set<ReviewTarget>, selection: Set<ReviewTarget>, onSelect: (Set<ReviewTarget>) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(
            pluralStringResource(R.plurals.rv_files_n, queue.pendingFileCount, queue.pendingFileCount),
            style = PeeringText.headline,
            color = PeeringColors.ink,
        )
        DiffCounts(queue.added, queue.removed)
        Text("", Modifier.weight(1f))
        if (selectable.isNotEmpty()) {
            val all = selection.containsAll(selectable)
            TextButton(onClick = { onSelect(if (all) emptySet() else selectable) }) {
                Text(stringResource(if (all) R.string.rv_clear else R.string.rv_select_all), color = PeeringColors.ink)
            }
        }
    }
}
