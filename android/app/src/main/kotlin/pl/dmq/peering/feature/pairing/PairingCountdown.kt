package pl.dmq.peering.feature.pairing

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.session.pairing.PairingDeadline
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** How long the computer still holds this pairing open, counted down where the person is busy with the code. Gone once passed. */
@Composable
internal fun PairingCountdown(deadlineMs: Long, modifier: Modifier = Modifier) {
    val left by produceState(PairingDeadline.remaining(deadlineMs, nowMs()), deadlineMs) {
        while (true) {
            value = PairingDeadline.remaining(deadlineMs, nowMs())
            delay(TICK_MS)
        }
    }
    val shown = left ?: return
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(AppIcons.timer, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(14.dp))
        Text(stringResource(R.string.pairing_expires, shown), style = PeeringText.footnote.copy(fontFeatureSettings = "tnum"), color = PeeringColors.muted)
    }
}

/** The presenter's clock. */
private fun nowMs() = System.nanoTime() / 1_000_000

private const val TICK_MS = 250L
