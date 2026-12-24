package pl.dmq.peering.feature.ssh

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import pl.dmq.peering.feature.terminal.ShellControlsState
import pl.dmq.peering.feature.terminal.TerminalHeader
import pl.dmq.peering.ssh.model.SshAuthMethod
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.session.LiveServer
import pl.dmq.peering.ssh.session.SshPhase
import pl.dmq.peering.ssh.transport.SshRecovery
import pl.dmq.peering.ui.nav.HideNavigationBar
import pl.dmq.peering.ui.theme.PeeringColors

/** One shell on a server. Stepping back to the list leaves it running. */
@Composable
internal fun SshSessionScreen(
    server: LiveServer,
    open: List<LiveServer>,
    hub: SshHub,
    method: SshAuthMethod,
    onBack: () -> Unit,
    onRecover: (SshRecovery) -> Unit,
) {
    val phase by server.session.phase.collectAsState()
    val stage by server.session.stage.collectAsState()
    var ending by remember { mutableStateOf<LiveServer?>(null) }
    val strip = shellsStillOpen(open)
    val canType = phase !is SshPhase.Ended
    HideNavigationBar()
    BackHandler(onBack = onBack)

    // The full connecting screen only for a first shell: with others open the tabs must stay.
    if (phase == SshPhase.Connecting && strip.size == 1) {
        SshConnectingStage(server.host, stage) { hub.servers.close(server.id) }
        return
    }
    Column(Modifier.fillMaxSize().background(PeeringColors.backdrop)) {
        TerminalHeader(onBack, onEnd = if (canType) ({ ending = server }) else null) {
            SshTabs(strip, server.id, onSelect = hub.servers::select, onEnd = { ending = it })
        }
        key(server.id) {
            val controls = remember { ShellControlsState() }
            var browsing by remember { mutableStateOf(false) }
            LaunchedEffect(Unit) { controls.typing = canType }
            PendingPanel(hub, phase, controls) { browsing = true }
            BackHandler(enabled = controls.panel != null) { controls.panel = null }
            SshShell(server, hub, method, controls, browsing, { browsing = it }, onRecover)
        }
    }
    ending?.let { target ->
        EndShellDialog(target, onEnd = { hub.servers.close(target.id); ending = null }, onKeep = { ending = null })
    }
}

/** The credential kind a server signs in with, which decides what a refused sign-in says. */
internal fun SshCredential?.methodOrPassword(): SshAuthMethod = this?.method ?: SshAuthMethod.PASSWORD
