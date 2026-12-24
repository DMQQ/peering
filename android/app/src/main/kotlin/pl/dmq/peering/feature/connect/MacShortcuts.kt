package pl.dmq.peering.feature.connect

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Terminal
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.history.LastActivity
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The tools a card opens straight into. */
internal enum class MacTool { Agents, Terminals, Files }

internal val SHORTCUTS_HEIGHT = 56.dp

internal fun LastActivity.tool(): MacTool = if (kind == LastActivity.Kind.Chat) MacTool.Agents else MacTool.Terminals

/** Straight to one tool of that computer. The one holding what was open last carries a dot and its name, and goes back to it. */
@Composable
internal fun MacShortcuts(
    resume: LastActivity?,
    enabled: Boolean,
    onOpen: (MacTool) -> Unit,
    onResume: (LastActivity) -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(modifier.fillMaxWidth().padding(12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        MacTool.entries.forEach { tool ->
            val resuming = resume?.takeIf { it.tool() == tool }
            Shortcut(tool, resuming?.title, enabled, Modifier.weight(1f)) {
                if (resuming != null) onResume(resuming) else onOpen(tool)
            }
        }
    }
}

@Composable
private fun Shortcut(tool: MacTool, resumeTitle: String?, enabled: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val title = stringResource(
        when (tool) {
            MacTool.Agents -> R.string.mac_agents
            MacTool.Terminals -> R.string.mac_terminals
            MacTool.Files -> R.string.mac_files
        },
    )
    val label = resumeTitle?.let { stringResource(R.string.mac_resume, it) } ?: title
    Box(
        modifier
            .height(44.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { contentDescription = label }
            .pressable(onClick, enabled = enabled)
            .clip(PillShape)
            .background(PeeringColors.ink.copy(alpha = 0.1f)),
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                val icon = when (tool) {
                    MacTool.Agents -> Icons.Outlined.AutoAwesome
                    MacTool.Terminals -> Icons.Outlined.Terminal
                    MacTool.Files -> Icons.Outlined.Folder
                }
                Icon(icon, null, tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
                Text(title, style = PeeringText.footnoteMedium, color = PeeringColors.ink, maxLines = 1)
            }
            if (resumeTitle != null) {
                Text(
                    resumeTitle,
                    style = PeeringText.caption2,
                    color = PeeringColors.muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 8.dp),
                )
            }
        }
        if (resumeTitle != null) {
            Box(Modifier.align(Alignment.TopEnd).padding(5.dp).size(9.dp).clip(CircleShape).background(PeeringColors.accent))
        }
    }
}
