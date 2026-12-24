package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.terminal.TerminalGlyphs
import pl.dmq.peering.ssh.session.LiveServer
import pl.dmq.peering.ssh.session.SshPhase
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.ShellTab
import pl.dmq.peering.ui.kit.ShellTabStrip
import pl.dmq.peering.ui.theme.PeeringColors

/** The shells not yet ended, redrawn as each one's phase changes. */
@Composable
internal fun shellsStillOpen(live: List<LiveServer>): List<LiveServer> = live.filter { server ->
    key(server.id) {
        val phase by server.session.phase.collectAsState()
        phase !is SshPhase.Ended
    }
}

/** Every open shell, on any server, on the shared strip. */
@Composable
internal fun SshTabs(shells: List<LiveServer>, selectedID: String, onSelect: (String) -> Unit, onEnd: (LiveServer) -> Unit) {
    val tabs = shells.map { server ->
        key(server.id) {
            val phase by server.session.phase.collectAsState()
            val selected = server.id == selectedID
            ShellTab(server.id, server.host.displayName, if (selected) PeeringColors.ink else PeeringColors.muted) {
                if (phase == SshPhase.Connecting) {
                    PeeringSpinner(size = 11.dp, color = PeeringColors.muted)
                } else {
                    Icon(TerminalGlyphs.terminal, null, tint = PeeringColors.muted, modifier = Modifier.size(12.dp))
                }
            }
        }
    }
    fun shell(id: String) = shells.firstOrNull { it.id == id }
    ShellTabStrip(
        tabs,
        selectedID,
        onSelect = onSelect,
        onClose = { shell(it)?.let(onEnd) },
        closeLabel = { stringResource(R.string.terminal_end_named, it) },
    ) { id, expanded, dismiss ->
        PeeringMenu(expanded = expanded, onDismiss = dismiss) {
            PeeringMenuItem(stringResource(R.string.terminal_end), icon = AppIcons.close, destructive = true, onClick = {
                dismiss()
                shell(id)?.let(onEnd)
            })
        }
    }
}
