package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.terminal.TerminalTab
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.ShellTab
import pl.dmq.peering.ui.kit.ShellTabStrip
import pl.dmq.peering.ui.theme.PeeringColors

/** What a tab can be asked to do besides being selected. */
class TerminalTabActions(
    val onSelect: (TerminalTab) -> Unit,
    val onClose: (TerminalTab) -> Unit,
    val onRename: (TerminalTab) -> Unit,
    val onCopy: (TerminalTab) -> Unit,
)

/** A Mac's shells on the shared strip, each wearing its state. */
@Composable
internal fun TerminalTabs(
    tabs: List<TerminalTab>,
    selectedID: String?,
    hasOutput: @Composable (TerminalTab) -> Boolean,
    actions: TerminalTabActions,
) {
    val shown = tabs.map { tab ->
        val mark = terminalMark(tab, hasOutput(tab))
        ShellTab(tab.id, tab.name, terminalNameColour(mark, tab.id == selectedID)) { TerminalMarkGlyph(mark) }
    }
    fun tab(id: String) = tabs.firstOrNull { it.id == id }
    ShellTabStrip(
        shown,
        selectedID,
        onSelect = { tab(it)?.let(actions.onSelect) },
        onClose = { tab(it)?.let(actions.onClose) },
        closeLabel = { stringResource(R.string.terminal_close_named, it) },
        onDoubleTap = { tab(it)?.let(actions.onRename) },
    ) { id, expanded, dismiss ->
        tab(id)?.let { TabMenu(expanded, dismiss, it, actions) }
    }
}

@Composable
private fun TabMenu(expanded: Boolean, onDismiss: () -> Unit, tab: TerminalTab, actions: TerminalTabActions) {
    PeeringMenu(expanded = expanded, onDismiss = onDismiss) {
        PeeringMenuItem(stringResource(R.string.terminal_rename), icon = AppIcons.edit, onClick = {
            onDismiss()
            actions.onRename(tab)
        })
        PeeringMenuItem(stringResource(R.string.terminal_copy), icon = AppIcons.copy, onClick = {
            onDismiss()
            actions.onCopy(tab)
        })
        PeeringMenuItem(stringResource(R.string.terminal_end), icon = AppIcons.close, destructive = true, onClick = {
            onDismiss()
            actions.onClose(tab)
        })
    }
}

/** A state's tint wins over selection, so a terminal wanting a password is found at a glance. */
private fun terminalNameColour(mark: TerminalMark, selected: Boolean): Color = when (mark) {
    TerminalMark.PASSWORD, TerminalMark.QUESTION -> PeeringColors.accent
    TerminalMark.FAILED -> PeeringColors.danger
    TerminalMark.STOPPED -> PeeringColors.ink.copy(alpha = 0.3f)
    else -> if (selected) PeeringColors.ink else PeeringColors.muted
}

@Composable
private fun TerminalMarkGlyph(mark: TerminalMark) {
    when (mark) {
        TerminalMark.STARTING -> PeeringSpinner(size = 11.dp, color = PeeringColors.muted)
        TerminalMark.PASSWORD -> MarkIcon(AppIcons.encrypted, PeeringColors.accent)
        TerminalMark.QUESTION -> MarkIcon(AppIcons.help, PeeringColors.accent)
        TerminalMark.FAILED -> MarkIcon(AppIcons.warning, PeeringColors.danger)
        TerminalMark.RUNNING -> MarkIcon(TerminalGlyphs.terminal, PeeringColors.muted)
        TerminalMark.STOPPED -> MarkIcon(TerminalGlyphs.terminal, PeeringColors.ink.copy(alpha = 0.3f))
    }
}

@Composable
private fun MarkIcon(icon: ImageVector, tint: Color) {
    Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(12.dp))
}
