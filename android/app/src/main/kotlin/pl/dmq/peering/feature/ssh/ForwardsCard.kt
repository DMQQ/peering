package pl.dmq.peering.feature.ssh

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ssh.model.SshPortForward
import pl.dmq.peering.ui.kit.ControlLink
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.PeeringListItem
import pl.dmq.peering.ui.kit.PeeringSwitch
import java.util.UUID

/** The tunnels saved with the server, edited here and saved with it. */
@Composable
internal fun ForwardsCard(forwards: List<SshPortForward>, onForwards: (List<SshPortForward>) -> Unit) {
    var editing by remember { mutableStateOf<SshPortForward?>(null) }
    var adding by remember { mutableStateOf(false) }
    val footer = if (forwards.any { it.isEnabled }) R.string.ssh_forwards_note_on else R.string.ssh_forwards_note_off
    fun replace(forward: SshPortForward) {
        val known = forwards.any { it.id == forward.id }
        onForwards(if (known) forwards.map { if (it.id == forward.id) forward else it } else forwards + forward)
    }

    ControlsCard(stringResource(R.string.ssh_forwards_card), footer = stringResource(footer)) {
        if (forwards.isEmpty()) PeeringListItem(headline = stringResource(R.string.ssh_forwards_none), bleed = false)
        forwards.forEach { forward ->
            PeeringListItem(
                headline = forward.displayName,
                supporting = forward.detail,
                onClick = { editing = forward },
                trailing = { PeeringSwitch(forward.isEnabled, { replace(forward.copy(isEnabled = it)) }) },
            )
        }
        ControlLink(stringResource(R.string.ssh_forward_add), Icons.Outlined.Add, { adding = true })
    }
    if (adding || editing != null) {
        ForwardEditorSheet(
            existing = forwards,
            editing = editing,
            newId = { UUID.randomUUID().toString() },
            onSave = {
                replace(it)
                adding = false
                editing = null
            },
            onDelete = { removed ->
                onForwards(forwards.filterNot { it.id == removed.id })
                editing = null
            },
            onDismiss = {
                adding = false
                editing = null
            },
        )
    }
}
