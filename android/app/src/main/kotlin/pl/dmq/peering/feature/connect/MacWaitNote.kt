package pl.dmq.peering.feature.connect

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.hosts.HostWaiting
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.kit.TonalButton
import pl.dmq.peering.ui.kit.cardBackground
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Under the card of a paired computer that nothing could reach: what the wait is for and the way to stop it, then what to check once it has run out. */
@Composable
internal fun MacWaitNote(status: HostWaiting.Status, relayIsOff: Boolean, onStop: () -> Unit, onLookAgain: () -> Unit) {
    val isLooking = status == HostWaiting.Status.LOOKING
    Column(Modifier.fillMaxWidth().cardBackground().padding(14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(
            verticalAlignment = if (isLooking) Alignment.CenterVertically else Alignment.Top,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                message(isLooking, relayIsOff),
                style = PeeringText.caption,
                color = PeeringColors.muted,
                modifier = Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite },
            )
            if (isLooking) {
                val stop = stringResource(R.string.mac_looking_stop)
                TonalButton(onStop, Modifier.semantics { contentDescription = stop }) {
                    Text(stringResource(R.string.mac_cancel), style = PeeringText.captionSemibold)
                }
            } else {
                IconButton(onStop) {
                    Icon(AppIcons.close, stringResource(R.string.failure_dismiss), tint = PeeringColors.muted, modifier = Modifier.size(16.dp))
                }
            }
        }
        if (!isLooking) {
            PrimaryButton(onLookAgain, Modifier.fillMaxWidth()) { Text(stringResource(R.string.mac_look_again)) }
        }
    }
}

@Composable
private fun message(isLooking: Boolean, relayIsOff: Boolean): String {
    if (isLooking) return stringResource(R.string.mac_looking_note)
    val notFound = stringResource(R.string.mac_not_found_note)
    return if (relayIsOff) notFound + "\n" + stringResource(R.string.mac_not_found_relay) else notFound
}
