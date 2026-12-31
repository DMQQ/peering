package pl.dmq.peering.feature.agents.changes

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.AgentIcons
import pl.dmq.peering.feature.agents.review.HiddenByFiltersRow
import pl.dmq.peering.session.agent.changes.ChangeTree
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.OutlinedPanel
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.AgentChangeKind

@Composable
internal fun ChangeList(ui: ChangesUi, changes: ChangesPresenter, onOpen: (String) -> Unit, onFilters: () -> Unit, modifier: Modifier) {
    LazyColumn(modifier, contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 28.dp)) {
        // No count, and no "No changes", before the computer has said which.
        if (ui.waiting) {
            item(key = "waiting") { Waiting() }
            return@LazyColumn
        }
        item(key = "summary") { Summary(ui) }
        if (ui.hidden > 0) item(key = "hidden") { HiddenByFiltersRow(ui.hidden, onFilters) }
        item(key = "mode") {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilterChip(!ui.showsAllFiles, { changes.showAllFiles(false) }, { Text(stringResource(R.string.rv_changed)) })
                FilterChip(ui.showsAllFiles, { changes.showAllFiles(true) }, { Text(stringResource(R.string.rv_all_files)) })
            }
        }
        if (ui.showsAllFiles) {
            val byPath = ui.entries.associateBy { it.path }
            items(ui.treeRows, key = { "tree-${it.path}" }) { row ->
                val entry = byPath[row.path].takeUnless { row.isFolder }
                TreeRow(row, entry, onClick = {
                    if (row.isFolder) changes.toggleFolder(row.path) else onOpen(row.path)
                })
                HorizontalDivider(color = PeeringColors.hairline)
            }
        } else if (ui.entries.isEmpty()) {
            item(key = "empty") { Empty(ui) }
        } else {
            items(ui.entries, key = { it.path }) { entry ->
                EntryRow(entry, showsFolder = true, onClick = { onOpen(entry.path) })
                HorizontalDivider(color = PeeringColors.hairline)
            }
        }
    }
}

@Composable
private fun Empty(ui: ChangesUi) {
    val message = when {
        ui.search.isNotEmpty() -> R.string.rv_no_match
        ui.hidden > 0 -> R.string.rv_all_hidden
        else -> R.string.changes_empty
    }
    Text(stringResource(message), style = PeeringText.subheadline, color = PeeringColors.muted, modifier = Modifier.fillMaxWidth().padding(top = 20.dp))
}

@Composable
private fun Summary(ui: ChangesUi) {
    OutlinedPanel(Modifier.fillMaxWidth().padding(bottom = 14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            val title = if (ui.entries.isEmpty()) {
                stringResource(R.string.changes_none)
            } else {
                pluralStringResource(R.plurals.changes_count, ui.entries.size, ui.entries.size)
            }
            Text(title, style = PeeringText.headline, color = PeeringColors.ink, modifier = Modifier.weight(1f))
            DiffCounts(ui.added, ui.removed)
        }
        ui.message?.let { Text(it, style = PeeringText.caption, color = PeeringColors.muted, modifier = Modifier.padding(top = 6.dp)) }
        if (ui.truncated) {
            Text(stringResource(R.string.changes_truncated), style = PeeringText.caption, color = PeeringColors.muted, modifier = Modifier.padding(top = 6.dp))
        }
    }
}

@Composable
private fun Waiting() {
    Row(
        Modifier.fillMaxWidth().padding(top = 30.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CircularProgressIndicator(color = PeeringColors.ink.copy(alpha = 0.7f), strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.changes_waiting), style = PeeringText.subheadline, color = PeeringColors.muted)
    }
}

@Composable
private fun TreeRow(row: ChangeTree.Row, entry: ChangeEntryUi?, onClick: () -> Unit) {
    val indent = Modifier.padding(start = 16.dp * row.depth)
    if (entry != null) {
        EntryRow(entry, showsFolder = false, onClick = onClick, modifier = indent)
        return
    }
    val clickable = if (row.isFolder) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier
    Row(
        Modifier.fillMaxWidth().then(clickable).then(indent).alpha(if (row.changedCount > 0) 1f else 0.5f).padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(
            if (row.isFolder) AppIcons.folder else AppIcons.file,
            contentDescription = null,
            tint = if (row.isFolder) PeeringColors.accent else PeeringColors.muted,
            modifier = Modifier.size(20.dp),
        )
        Text(row.name, style = PeeringText.subheadlineMedium, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        if (row.isFolder && row.changedCount > 0) {
            Text("${row.changedCount}", style = PeeringText.caption.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.muted)
        }
    }
}

@Composable
private fun EntryRow(entry: ChangeEntryUi, showsFolder: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).then(modifier).padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(AppIcons.file, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(20.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(entry.name, style = PeeringText.subheadlineMedium, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (showsFolder && entry.folder.isNotEmpty()) {
                Text(entry.folder, style = PeeringText.caption2Monospaced, color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        if (entry.editedByAgent) Icon(AppIcons.sparkles, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(14.dp))
        if (entry.commentCount > 0) {
            Text("${entry.commentCount}", style = PeeringText.caption.copy(fontWeight = FontWeight.Bold), color = PeeringColors.accent)
        }
        DiffCounts(entry.added, entry.removed)
        Text(
            kindMarker(entry.kind),
            style = PeeringText.caption.copy(fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace),
            color = PeeringColors.muted,
            modifier = Modifier.size(12.dp),
        )
    }
}

internal fun kindMarker(kind: AgentChangeKind?): String = when (kind) {
    AgentChangeKind.MODIFIED -> "M"
    AgentChangeKind.ADDED -> "A"
    AgentChangeKind.DELETED -> "D"
    AgentChangeKind.UNTRACKED -> "U"
    null -> "·"
}
