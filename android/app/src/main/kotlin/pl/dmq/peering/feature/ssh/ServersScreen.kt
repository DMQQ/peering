package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.terminal.TerminalGlyphs
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.session.LiveServer
import pl.dmq.peering.ssh.session.SshShellPanel
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.TabScreen
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/** What a card or its menu can ask for. */
internal class ServerRowActions(
    val open: (SshHost, SshShellPanel?) -> Unit,
    val openAnother: (SshHost) -> Unit,
    val end: (LiveServer) -> Unit,
    val edit: (SshHost) -> Unit,
    val showPublicKey: (SshHost) -> Unit,
    val forgetSignIn: (SshHost) -> Unit,
    val forgetKey: (SshHost) -> Unit,
    val delete: (SshHost) -> Unit,
)

/** What the list knows about a server that its card needs to decide on menu items. */
internal class ServerFacts(val hasSignIn: Boolean, val hasKey: Boolean, val hasPrivateKey: Boolean)

/** [shells] are the ones still open. A server deleted while its shell runs stays listed, so the shell is never out of reach. */
@Composable
internal fun ServersScreen(
    hosts: List<SshHost>,
    shells: List<LiveServer>,
    previews: Map<String, List<String>>,
    facts: (SshHost) -> ServerFacts,
    actions: ServerRowActions,
    onAdd: () -> Unit,
) {
    val listed = hosts + shells.map { it.host }.filter { open -> hosts.none { it.id == open.id } }.distinctBy { it.id }
    val add: (@Composable () -> Unit)? = if (hosts.isEmpty()) null else ({
        IconButton(onClick = onAdd) { Icon(TerminalGlyphs.add, stringResource(R.string.ssh_add), tint = PeeringColors.ink) }
    })
    TabScreen(stringResource(R.string.ssh_title), detail = null, action = add) {
        Text(stringResource(R.string.ssh_your_servers), style = PeeringText.footnoteMedium, color = PeeringColors.muted)
        if (listed.isEmpty()) EmptyServers(onAdd)
        listed.forEach { host ->
            key(host.id) {
                val own = shells.filter { it.host.id == host.id }
                val shell = own.firstOrNull()
                val phase = shell?.session?.phase?.collectAsState()?.value
                ServerCard(
                    host,
                    preview = previews[host.id] ?: listOf("$ ssh ${host.detail}"),
                    phase = phase,
                    open = { actions.open(host, it) },
                    menu = { CardMenu(host, own, facts(host), actions) },
                )
            }
        }
    }
}

@Composable
private fun EmptyServers(onAdd: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().clip(peeringShapes.large).background(PeeringColors.surface).padding(14.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        TerminalPicture(listOf("$ ssh you@your-server"))
        Text(stringResource(R.string.ssh_card_empty_title), style = PeeringText.display(size = 22f), color = PeeringColors.ink, textAlign = TextAlign.Center)
        Text(stringResource(R.string.ssh_card_empty_body), style = PeeringText.subheadline, color = PeeringColors.muted, textAlign = TextAlign.Center)
        AddServerButton(onAdd)
    }
}

/** A menu rather than a long press: nothing mentions the gesture, and forgetting a key is needed exactly when the connection has failed. */
@Composable
private fun CardMenu(host: SshHost, shells: List<LiveServer>, facts: ServerFacts, actions: ServerRowActions) {
    var open by remember { mutableStateOf(false) }
    fun run(action: () -> Unit): () -> Unit = {
        open = false
        action()
    }
    Box {
        IconButton(onClick = { open = true }, Modifier.size(44.dp).clip(CircleShape).background(PeeringColors.containerHigh)) {
            Icon(AppIcons.more, stringResource(R.string.ssh_row_more, host.displayName), Modifier.size(20.dp), tint = PeeringColors.ink)
        }
        PeeringMenu(open, onDismiss = { open = false }) {
            shells.forEach { shell ->
                PeeringMenuItem(stringResource(R.string.ssh_card_end_shell, shell.host.displayName), run { actions.end(shell) }, icon = AppIcons.close, destructive = true)
            }
            PeeringMenuItem(stringResource(R.string.terminal_dock_new), run { actions.openAnother(host) }, icon = TerminalGlyphs.add)
            PeeringMenuItem(stringResource(R.string.ssh_menu_edit), run { actions.edit(host) }, icon = AppIcons.edit)
            if (facts.hasPrivateKey) PeeringMenuItem(stringResource(R.string.ssh_menu_public_key), run { actions.showPublicKey(host) }, icon = AppIcons.copy)
            if (facts.hasSignIn) PeeringMenuItem(stringResource(R.string.ssh_menu_forget_signin), run { actions.forgetSignIn(host) }, destructive = true)
            if (facts.hasKey) PeeringMenuItem(stringResource(R.string.ssh_menu_forget_key), run { actions.forgetKey(host) }, destructive = true)
            PeeringMenuItem(stringResource(R.string.ssh_menu_delete), run { actions.delete(host) }, icon = AppIcons.delete, destructive = true)
        }
    }
}
