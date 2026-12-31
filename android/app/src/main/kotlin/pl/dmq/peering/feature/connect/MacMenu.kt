package pl.dmq.peering.feature.connect

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuDivider
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** What a paired computer's menu can do. */
internal data class MacMenuActions(
    val hasSavedPassword: () -> Boolean,
    val onConnectVia: (ConnectVia) -> Unit,
    val onWake: () -> Unit,
    val onRename: () -> Unit,
    val onChoosePicture: () -> Unit,
    val onForgetPassword: () -> Unit,
    val onForget: () -> Unit,
)

/** The menu on a paired computer's card: the route, waking it, its name here, and forgetting it. */
@Composable
internal fun MacMenu(row: HostRow, facts: () -> MacFacts, busy: Boolean, actions: MacMenuActions, modifier: Modifier = Modifier) {
    var open by remember { mutableStateOf(false) }
    fun choose(action: () -> Unit) {
        open = false
        action()
    }
    Box(modifier) {
        IconButton(onClick = { open = true }, modifier = Modifier.clip(CircleShape).background(PeeringColors.onInk.copy(alpha = 0.35f))) {
            Icon(AppIcons.more, stringResource(R.string.mac_more), tint = PeeringColors.ink)
        }
        PeeringMenu(open, { open = false }) {
            val current = remember(open) { facts() }
            RouteItems(row, current.offers, busy) { via -> choose { actions.onConnectVia(via) } }
            PeeringMenuItem(
                title = stringResource(if (row.wake == WakeState.NoAddress) R.string.mac_wake_no_address else R.string.mac_wake),
                onClick = { choose(actions.onWake) },
                icon = AppIcons.power,
                enabled = row.wake == WakeState.Available,
            )
            PeeringMenuDivider()
            PeeringMenuItem(title = stringResource(R.string.mac_rename), onClick = { choose(actions.onRename) }, icon = AppIcons.edit)
            PeeringMenuItem(title = stringResource(R.string.mac_picture), onClick = { choose(actions.onChoosePicture) }, icon = AppIcons.display)
            if (remember(open) { actions.hasSavedPassword() }) {
                PeeringMenuItem(title = stringResource(R.string.mac_forget_password), onClick = { choose(actions.onForgetPassword) })
            }
            PeeringMenuItem(title = stringResource(R.string.mac_forget), onClick = { choose(actions.onForget) }, icon = AppIcons.delete, destructive = true)
        }
    }
}

@Composable
private fun RouteItems(row: HostRow, offers: RouteOffers, busy: Boolean, onVia: (ConnectVia) -> Unit) {
    Text(
        stringResource(R.string.mac_section_connection),
        style = PeeringText.caption,
        color = PeeringColors.muted,
        modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
    )
    val free = !busy && row.status != HostStatus.Connected
    PeeringMenuItem(title = stringResource(R.string.mac_via_lan), onClick = { onVia(ConnectVia.Lan) }, icon = AppIcons.wifi, enabled = free && offers.lan)
    PeeringMenuItem(title = stringResource(R.string.mac_via_relay), onClick = { onVia(ConnectVia.Relay) }, icon = AppIcons.network, enabled = free && offers.relay)
    PeeringMenuItem(title = stringResource(R.string.mac_via_tailscale), onClick = { onVia(ConnectVia.Tailscale) }, icon = AppIcons.network, enabled = free && offers.tailscale)
}
