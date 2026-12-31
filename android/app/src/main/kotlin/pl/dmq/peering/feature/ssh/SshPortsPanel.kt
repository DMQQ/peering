package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshPortForward
import pl.dmq.peering.ssh.session.ForwardStatus
import pl.dmq.peering.ssh.session.SshServers
import pl.dmq.peering.ui.kit.TonalButton
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes
import java.util.UUID

/** The dock's pull-up panel of this server's forwards. [fallback] stands in for a server deleted while its shell is open. */
@Composable
internal fun SshPortsPanel(fallback: SshHost, servers: SshServers) {
    val hosts by servers.hosts.collectAsState()
    val host = hosts.firstOrNull { it.id == fallback.id } ?: fallback
    val status by remember(host.id) { servers.forwardStatus(host.id) }.collectAsState()
    var editing by remember { mutableStateOf<SshPortForward?>(null) }
    var adding by remember { mutableStateOf(false) }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(stringResource(R.string.terminal_ports_heading), style = PeeringText.subheadline, color = PeeringColors.muted)
        host.forwards.forEach { forward ->
            ForwardRow(
                forward,
                status[forward.id],
                onToggle = { running -> if (running) servers.stopForward(host.id, forward.id) else servers.startForward(host.id, forward) },
                onEdit = { editing = forward },
            )
        }
        TonalButton({ adding = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ssh_forward_add)) }
        Text(stringResource(R.string.terminal_ports_footer), style = PeeringText.caption, color = PeeringColors.muted)
    }
    if (adding || editing != null) {
        ForwardEditorSheet(
            existing = host.forwards,
            editing = editing,
            newId = { UUID.randomUUID().toString() },
            onSave = { forward ->
                val known = host.forwards.any { it.id == forward.id }
                val list = if (known) host.forwards.map { if (it.id == forward.id) forward else it } else host.forwards + forward
                servers.save(host.copy(forwards = list))
                servers.stopForward(host.id, forward.id)
                servers.startForward(host.id, forward)
                adding = false
                editing = null
            },
            onDelete = { forward ->
                servers.stopForward(host.id, forward.id)
                servers.save(host.copy(forwards = host.forwards.filterNot { it.id == forward.id }))
                editing = null
            },
            onDismiss = {
                adding = false
                editing = null
            },
        )
    }
}

@Composable
private fun ForwardRow(forward: SshPortForward, status: ForwardStatus?, onToggle: (running: Boolean) -> Unit, onEdit: () -> Unit) {
    val running = status is ForwardStatus.Running
    val tint = when (status) {
        is ForwardStatus.Running -> if (status.problem == null) PeeringColors.added else PeeringColors.caution
        is ForwardStatus.Failed -> PeeringColors.danger
        ForwardStatus.Stopped, null -> PeeringColors.muted
    }
    Row(
        Modifier.fillMaxWidth().background(PeeringColors.surface, peeringShapes.large).tappable(onEdit).padding(14.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val idle = status == null || status == ForwardStatus.Stopped
        Box(Modifier.size(9.dp).background(if (idle) Color.White.copy(alpha = 0.18f) else tint, CircleShape))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(forward.displayName, style = PeeringText.headline, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(forward.detail, style = PeeringText.caption2Monospaced.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.muted, maxLines = 1)
            val words = when (status) {
                is ForwardStatus.Running -> status.problem ?: stringResource(R.string.ssh_forward_running)
                is ForwardStatus.Failed -> status.reason
                ForwardStatus.Stopped, null -> stringResource(R.string.ssh_forward_stopped)
            }
            Text(words, style = PeeringText.caption, color = tint)
        }
        TonalButton({ onToggle(running) }, Modifier.height(36.dp)) {
            Text(
                stringResource(if (running) R.string.terminal_forward_stop else R.string.terminal_forward_start),
                color = if (running) PeeringColors.ink else PeeringColors.accent,
            )
        }
    }
}
