package pl.dmq.peering.feature.pairing

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.controller.MAX_PAIRING_ATTEMPTS
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.StepDetail
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The step where the six digits on the computer are given to the phone, by typing or by scanning. */
@Composable
internal fun PairingCodeEntry(screen: PairingCodeScreen.EnteringCode, actions: PairingActions, hostName: String?) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        StepDetail(stringResource(R.string.pairing_code_detail_named, hostName ?: stringResource(R.string.first_your_mac)))
        PairingCodeCells(attempts = screen.attempts, wrong = screen.error != null, onComplete = actions.onDigitsEntered)
        if (screen.error != null) {
            val left = (MAX_PAIRING_ATTEMPTS - screen.attempts).coerceAtLeast(1)
            Text(
                stringResource(R.string.pairing_code_wrong) + " " + pluralStringResource(R.plurals.pairing_code_tries_left, left, left),
                style = PeeringText.footnote,
                color = PeeringColors.danger,
            )
        }
        PairingCountdown(actions.deadlineMs)
        val scan = actions.onScan
        if (scan != null) {
            Row(
                Modifier.fillMaxWidth().height(40.dp).tappable(scan),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(AppIcons.qrScanner, null, tint = PeeringColors.muted, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text(stringResource(R.string.pairing_code_scan), style = PeeringText.subheadlineMedium, color = PeeringColors.muted)
            }
        }
    }
}

/** What the phone says once its half is done: a typed code still waits on a click there, a scanned one is only being sealed. */
@Composable
internal fun PairingApproveDetail(actions: PairingActions, hostName: String?) {
    val name = hostName ?: stringResource(R.string.first_your_mac)
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        StepDetail(stringResource(if (actions.scanned) R.string.pairing_finishing else R.string.pairing_code_waiting_named, name))
        PeeringSpinner(color = PeeringColors.ink)
        if (!actions.scanned) PairingCountdown(actions.deadlineMs)
    }
}

@Composable
internal fun approveTitle(actions: PairingActions): String =
    stringResource(if (actions.scanned) R.string.pairing_securing else R.string.pairing_mac_approve)
