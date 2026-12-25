package pl.dmq.peering.feature.agents.review

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.AgentIcons
import pl.dmq.peering.session.agent.changes.ReviewFilter
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.StatusCardShape
import pl.dmq.peering.wire.AgentChangeKind

/** What the review lists leave out. Changes apply at once and are remembered. */
@Composable
fun FilterSheet(
    filter: ReviewFilter,
    onChange: (ReviewFilter) -> Unit,
    onDismiss: () -> Unit,
    offersAgentRule: Boolean = false,
) {
    PeeringSheet(onDismiss = onDismiss, scrollable = true) {
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.rv_filters), style = PeeringText.headline, color = PeeringColors.ink)
                Spacer(Modifier.weight(1f))
                if (!(if (offersAgentRule) filter.isDefault else filter.isDefaultIgnoringAgentRule)) {
                    TextButton(onClick = { onChange(ReviewFilter()) }) { Text(stringResource(R.string.rv_reset), color = PeeringColors.accent) }
                }
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.rv_done), color = PeeringColors.accent) }
            }
            Card(stringResource(R.string.rv_show)) {
                Toggle(stringResource(R.string.rv_hide_folders), filter.hidesHiddenFolders) { onChange(filter.copy(hidesHiddenFolders = it)) }
                Toggle(stringResource(R.string.rv_untracked_files), filter.showsUntracked) { onChange(filter.copy(showsUntracked = it)) }
                if (offersAgentRule) {
                    Toggle(stringResource(R.string.rv_only_agent), filter.onlyAgentEdited) { onChange(filter.copy(onlyAgentEdited = it)) }
                }
            }
            Kinds(filter, onChange)
            Patterns(filter, onChange)
            Text(stringResource(R.string.rv_shared_note), style = PeeringText.footnote, color = PeeringColors.muted)
        }
    }
}

@Composable
private fun Card(title: String, content: @Composable ColumnScope.() -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = PeeringText.footnoteMedium, color = PeeringColors.muted)
        Column(
            Modifier.fillMaxWidth().clip(StatusCardShape).background(PeeringColors.ink.copy(alpha = 0.07f)).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            content = content,
        )
    }
}

@Composable
private fun Toggle(title: String, on: Boolean, change: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = PeeringText.subheadline, color = PeeringColors.ink, modifier = Modifier.weight(1f))
        Switch(checked = on, onCheckedChange = change)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Kinds(filter: ReviewFilter, onChange: (ReviewFilter) -> Unit) {
    Card(stringResource(R.string.rv_kinds)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AgentChangeKind.entries.forEach { kind ->
                val title = when (kind) {
                    AgentChangeKind.MODIFIED -> R.string.rv_modified
                    AgentChangeKind.ADDED -> R.string.rv_added
                    AgentChangeKind.DELETED -> R.string.rv_deleted
                    AgentChangeKind.UNTRACKED -> R.string.rv_untracked
                }
                FilterChip(selected = kind in filter.kinds, onClick = { onChange(filter.toggling(kind)) }, label = { Text(stringResource(title)) })
            }
        }
    }
}

@Composable
private fun Patterns(filter: ReviewFilter, onChange: (ReviewFilter) -> Unit) {
    var pattern by remember { mutableStateOf("") }
    Card(stringResource(R.string.rv_patterns)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PeeringTextField(pattern, { pattern = it }, label = stringResource(R.string.rv_pattern_field), modifier = Modifier.weight(1f), monospaced = true)
            IconButton(
                enabled = pattern.isNotBlank(),
                onClick = {
                    onChange(filter.addingPattern(pattern))
                    pattern = ""
                },
            ) {
                Icon(AgentIcons.plus, contentDescription = stringResource(R.string.rv_add_pattern), tint = PeeringColors.ink)
            }
        }
        filter.hiddenPatterns.forEach { entry ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(entry, style = PeeringText.footnote.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.ink, modifier = Modifier.weight(1f))
                IconButton(onClick = { onChange(filter.removingPattern(entry)) }) {
                    Icon(AppIcons.close, contentDescription = stringResource(R.string.rv_remove_pattern), tint = PeeringColors.ink.copy(alpha = 0.6f), modifier = Modifier.size(16.dp))
                }
            }
        }
        Text(stringResource(R.string.rv_patterns_footer), style = PeeringText.caption, color = PeeringColors.muted)
    }
}
