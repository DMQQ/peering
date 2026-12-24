package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Hub
import androidx.compose.material.icons.outlined.Hub
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.terminal.ShellControls
import pl.dmq.peering.feature.terminal.ShellControlsState
import pl.dmq.peering.feature.terminal.ShellFiles
import pl.dmq.peering.feature.terminal.ShellPanel
import pl.dmq.peering.feature.terminal.ShellPorts
import pl.dmq.peering.feature.terminal.ShellTarget
import pl.dmq.peering.feature.terminal.TerminalCanvas
import pl.dmq.peering.feature.terminal.TerminalOutput
import pl.dmq.peering.feature.terminal.TerminalStarting
import pl.dmq.peering.feature.terminal.hasPrinted
import pl.dmq.peering.ssh.model.SshAuthMethod
import pl.dmq.peering.ssh.session.ForwardStatus
import pl.dmq.peering.ssh.session.LiveServer
import pl.dmq.peering.ssh.session.SshPhase
import pl.dmq.peering.ssh.session.SshShellPanel
import pl.dmq.peering.ssh.transport.SshRecovery

/** The output, files or ended panel of one shell, over the dock. */
@Composable
internal fun SshShell(
    server: LiveServer,
    hub: SshHub,
    method: SshAuthMethod,
    controls: ShellControlsState,
    browsing: Boolean,
    setBrowsing: (Boolean) -> Unit,
    onRecover: (SshRecovery) -> Unit,
) {
    val phase by server.session.phase.collectAsState()
    val shells by server.terminals.state.collectAsState()
    val tab = shells.selected
    val canType = phase !is SshPhase.Ended
    val send = { text: String -> if (tab != null) server.terminals.input(tab.id, text) }
    val target = ShellTarget(
        isEnabled = canType,
        isBrowsing = browsing,
        send = send,
        toggleFiles = { controls.typing = false; setBrowsing(!browsing) },
        newShell = { hub.servers.openAnother(server.host) },
        ports = ShellPorts(portsIcon(hub, server.host.id)) { SshPortsPanel(server.host, hub.servers) },
    )
    ShellControls(controls, target, hub.terminalPreferences) {
        val connecting = stringResource(R.string.terminal_connecting_to, server.host.displayName)
        val resolver = LocalContext.current.contentResolver
        when {
            browsing -> ShellFiles(
                hub.files(server, resolver),
                isEnabled = canType,
                endedMessage = R.string.terminal_shell_browse_ended,
                send = send,
                onClose = { setBrowsing(false) },
                onReveal = {
                    setBrowsing(false)
                    controls.typing = true
                },
            )
            !canType -> EndedShell(server, hub, method, onRecover)
            tab != null -> TerminalOutput(server.terminals, tab, hub.terminalPreferences, controls, connecting)
            else -> TerminalStarting(connecting)
        }
    }
}

/** The log stays readable over a compact panel; with nothing printed the panel has the screen. */
@Composable
private fun EndedShell(server: LiveServer, hub: SshHub, method: SshAuthMethod, onRecover: (SshRecovery) -> Unit) {
    val phase by server.session.phase.collectAsState()
    val failure = (phase as? SshPhase.Ended)?.failure
    val tab = server.terminals.state.collectAsState().value.selected
    val textSize by hub.terminalPreferences.textSize.size.collectAsState()
    if (tab != null && server.terminals.frames(tab.id).value.hasPrinted()) {
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.weight(1f).fillMaxWidth()) {
                TerminalCanvas(
                    server.terminals.frames(tab.id),
                    typing = false, showsCursor = false, fontSize = textSize.points,
                )
            }
            SshEndedPanel(failure, server.session.wasLive, method, compact = true, onRecover)
        }
    } else {
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), contentAlignment = Alignment.Center) {
            SshEndedPanel(failure, server.session.wasLive, method, compact = false, onRecover)
        }
    }
}

@Composable
private fun portsIcon(hub: SshHub, hostId: String) =
    remember(hostId) { hub.servers.forwardStatus(hostId) }.collectAsState().value.values.let { states ->
        when {
            states.any { it is ForwardStatus.Failed } -> Icons.Outlined.Warning
            states.any { it == ForwardStatus.Running } -> Icons.Filled.Hub
            else -> Icons.Outlined.Hub
        }
    }

/** A shell opened from Files or Ports shows that panel once it is up, keyboard down. */
@Composable
internal fun PendingPanel(hub: SshHub, phase: SshPhase, controls: ShellControlsState, onFiles: () -> Unit) {
    val pending by hub.servers.pendingPanel.collectAsState()
    LaunchedEffect(phase, pending) {
        if (phase != SshPhase.Live || pending == null) return@LaunchedEffect
        val panel = hub.servers.takePendingPanel() ?: return@LaunchedEffect
        controls.typing = false
        when (panel) {
            SshShellPanel.FILES -> onFiles()
            SshShellPanel.PORTS -> controls.panel = ShellPanel.PORTS
        }
    }
}
