package pl.dmq.peering.feature.ssh

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.session.LiveServer
import pl.dmq.peering.ssh.transport.SshRecovery

/** What the list screen has open over it. */
private sealed interface Overlay {
    data object Adding : Overlay

    data class Editing(val host: SshHost) : Overlay

    data class PublicKey(val host: SshHost) : Overlay

    data class ForgettingSignIn(val host: SshHost) : Overlay

    data class Deleting(val host: SshHost) : Overlay
}

/** The Servers tab: the list of servers, or the open server over it. Every question on the way to a shell is asked from here. */
@Composable
internal fun ServersTab(hub: SshHub) {
    val servers = hub.servers
    val hosts by servers.hosts.collectAsState()
    val live by servers.live.collectAsState()
    val selected by servers.selected.collectAsState()
    var overlay by remember { mutableStateOf<Overlay?>(null) }
    var ending by remember { mutableStateOf<LiveServer?>(null) }
    val open = live.firstOrNull { it.id == selected }
    LaunchedEffect(Unit) { withContext(Dispatchers.IO) { servers.reload() } }

    if (open != null) {
        SshSessionScreen(
            server = open,
            open = live,
            hub = hub,
            method = servers.storedCredential(open.host).methodOrPassword(),
            onBack = servers::leave,
            onRecover = { recovery ->
                if (recovery == SshRecovery.EDIT) overlay = Overlay.Editing(open.host) else servers.recover(open.id, recovery)
            },
        )
    } else {
        val previews by servers.previews.collectAsState()
        ServersScreen(
            hosts = hosts,
            shells = shellsStillOpen(live),
            previews = previews,
            facts = { host -> ServerFacts(servers.hasStoredCredential(host), servers.isKeyKnown(host), servers.storedCredential(host) is SshCredential.Key) },
            actions = ServerRowActions(
                open = servers::requestOpen,
                openAnother = servers::openAnother,
                end = { ending = it },
                edit = { overlay = Overlay.Editing(it) },
                showPublicKey = { overlay = Overlay.PublicKey(it) },
                forgetSignIn = { overlay = Overlay.ForgettingSignIn(it) },
                forgetKey = servers::forgetKey,
                delete = { overlay = Overlay.Deleting(it) },
            ),
            onAdd = { overlay = Overlay.Adding },
        )
        ending?.let { shell ->
            EndShellDialog(shell, onEnd = { servers.close(shell.id); ending = null }, onKeep = { ending = null })
        }
    }
    ServerOverlays(hub, overlay) { overlay = null }
    ServerQuestions(hub)
}

@Composable
private fun ServerOverlays(hub: SshHub, overlay: Overlay?, dismiss: () -> Unit) {
    val servers = hub.servers
    when (overlay) {
        null -> Unit
        Overlay.Adding -> HostEditorSheet(
            existing = null, storedKey = null, hasPasscode = false, newId = servers::newHostId,
            onSave = { result -> save(hub, result); dismiss() }, onDismiss = dismiss,
        )
        is Overlay.Editing -> HostEditorSheet(
            existing = overlay.host,
            storedKey = (servers.storedCredential(overlay.host) as? SshCredential.Key)?.pair,
            hasPasscode = servers.hasPasscode(overlay.host),
            newId = servers::newHostId,
            onSave = { result -> save(hub, result); dismiss() },
            onDismiss = dismiss,
        )
        is Overlay.PublicKey -> (servers.storedCredential(overlay.host) as? SshCredential.Key)?.let { PublicKeySheet(it.pair, dismiss) }
        is Overlay.Deleting -> DeleteServerDialog(
            overlay.host,
            onDelete = { servers.delete(overlay.host); dismiss() },
            onKeep = dismiss,
        )
        is Overlay.ForgettingSignIn -> ForgetSignInDialog(
            overlay.host,
            onForget = { servers.forgetCredential(overlay.host); dismiss() },
            onKeep = dismiss,
        )
    }
}

private fun save(hub: SshHub, result: EditorResult) {
    hub.servers.save(result.host, result.passcode)
    if (result.forgetCredential) hub.servers.forgetCredential(result.host)
    hub.servers.apply(result.credential, result.host, result.rememberPassword)
}
