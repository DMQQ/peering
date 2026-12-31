package pl.dmq.peering.feature.agents.changes

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.review.reviewPromptWords
import pl.dmq.peering.feature.agents.review.ReviewSearchBar
import pl.dmq.peering.feature.agents.review.LocalReviewShelf
import pl.dmq.peering.feature.agents.review.FilterSheet
import pl.dmq.peering.feature.agents.AgentIcons
import pl.dmq.peering.feature.agents.AgentsPort
import pl.dmq.peering.feature.agents.github.GitHubSheet
import pl.dmq.peering.session.agent.changes.ReviewPromptWords
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.theme.OutlinedPanel
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.AgentChangeKind

/**
 * The files git reports as changed in a chat's folder, one tap from a diff each, with the way to commit and push them
 * and to send the comments written on them back to the agent. Back from a diff returns to the list, and back from the
 * list closes the screen.
 */
@Composable
fun ChangesScreen(
    changes: ChangesPresenter,
    commit: CommitPresenter,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    initialPath: String? = null,
    onShowGitHub: (() -> Unit)? = null,
    fileAction: (@Composable (path: String) -> Unit)? = null,
) {
    val ui by changes.ui.collectAsState()
    var openPath by remember { mutableStateOf(initialPath) }
    var committing by remember { mutableStateOf(false) }
    var filtering by remember { mutableStateOf(false) }
    val words = reviewPromptWords()
    LaunchedEffect(changes) { changes.refresh() }
    BackHandler(enabled = openPath == null, onBack = onClose)

    Surface(modifier.fillMaxSize(), color = PeeringColors.backdrop) {
        val path = openPath
        val entry = path?.let(changes::entry)
        if (path != null && entry != null) {
            ChangeFileScreen(changes, entry, onBack = { openPath = null }, action = fileAction?.let { action -> { action(path) } })
        } else {
            Column(Modifier.fillMaxSize()) {
                TopBar(canCommit = ui.canCommit, onClose = onClose, onCommit = { committing = true })
                ChangeList(ui, changes, onOpen = { openPath = it }, onFilters = { filtering = true }, modifier = Modifier.weight(1f))
                BottomBar(
                    commentCount = ui.comments.size,
                    search = ui.search,
                    onSearch = changes::search,
                    filtered = !ui.filter.isDefault,
                    onFilters = { filtering = true },
                    onRefresh = changes::refresh,
                    onShowGitHub = onShowGitHub?.takeIf { ui.canCommit },
                    onSend = {
                        if (changes.sendReview(words)) onClose()
                    },
                )
            }
        }
    }
    if (committing) CommitSheet(commit, onDismiss = { committing = false })
    if (filtering) FilterSheet(ui.filter, changes::setFilter, onDismiss = { filtering = false }, offersAgentRule = true)
}

@Composable
private fun TopBar(canCommit: Boolean, onClose: () -> Unit, onCommit: () -> Unit) {
    Row(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onClose) {
            Icon(AppIcons.close, contentDescription = stringResource(R.string.changes_close), tint = PeeringColors.ink)
        }
        Text(
            stringResource(R.string.changes_title),
            style = PeeringText.subheadlineSemibold.copy(fontSize = 17.sp),
            color = PeeringColors.ink,
            modifier = Modifier.weight(1f),
        )
        Text(
            stringResource(R.string.commit_title),
            style = PeeringText.subheadlineSemibold,
            color = if (canCommit) PeeringColors.accent else PeeringColors.tertiary,
            modifier = Modifier
                .clickable(enabled = canCommit, role = Role.Button, onClick = onCommit)
                .padding(horizontal = 16.dp, vertical = 14.dp),
        )
    }
}

@Composable
private fun BottomBar(
    commentCount: Int,
    search: String,
    onSearch: (String) -> Unit,
    filtered: Boolean,
    onFilters: () -> Unit,
    onRefresh: () -> Unit,
    onSend: () -> Unit,
    onShowGitHub: (() -> Unit)?,
) {
    Column(Modifier.fillMaxWidth().navigationBarsPadding()) {
        if (commentCount > 0) {
            PrimaryButton(onClick = onSend, modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                Icon(AgentIcons.sendPlane, contentDescription = null, modifier = Modifier.size(18.dp))
                Text(
                    pluralStringResource(R.plurals.changes_send_comments, commentCount, commentCount),
                    style = PeeringText.subheadlineSemibold,
                    modifier = Modifier.padding(start = 8.dp),
                )
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            ReviewSearchBar(search, onSearch, filtered, onFilters, Modifier.weight(1f))
            IconButton(onClick = onRefresh) {
                Icon(AppIcons.refresh, contentDescription = stringResource(R.string.changes_refresh), tint = PeeringColors.ink)
            }
            if (onShowGitHub != null) {
                IconButton(onClick = onShowGitHub) {
                    Icon(AgentIcons.pullRequest, contentDescription = "GitHub", tint = PeeringColors.ink)
                }
            }
        }
    }
}

/** The Changes screen over a chat, with its presenters tied to that chat. */
@Composable
fun ChangesOverlay(
    port: AgentsPort,
    sessionID: String,
    onClose: () -> Unit,
    initialPath: String? = null,
    fileAction: (@Composable (path: String) -> Unit)? = null,
) {
    val scope = rememberCoroutineScope()
    val shelf = LocalReviewShelf.current
    val changes = remember(sessionID, shelf) { ChangesPresenter(port, sessionID, scope, shelf) }
    val commit = remember(sessionID, shelf) { CommitPresenter(port, sessionID, scope, shelf) }
    var showingGitHub by remember(sessionID) { mutableStateOf(false) }
    ChangesScreen(
        changes,
        commit,
        onClose = onClose,
        initialPath = initialPath,
        onShowGitHub = { showingGitHub = true },
        fileAction = fileAction,
    )
    if (showingGitHub) GitHubSheet(port, sessionID, onDismiss = { showingGitHub = false })
}
