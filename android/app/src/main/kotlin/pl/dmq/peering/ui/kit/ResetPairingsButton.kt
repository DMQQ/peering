package pl.dmq.peering.ui.kit

import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The way out of damaged pairings, asking first because the Macs have to be paired again. */
@Composable
internal fun ResetPairingsButton(onReset: () -> Unit) {
    var confirming by remember { mutableStateOf(false) }
    TextButton(onClick = { confirming = true }) {
        Text(stringResource(R.string.pairings_reset), style = PeeringText.captionSemibold, color = PeeringColors.danger)
    }
    if (confirming) {
        PeeringAlert(
            title = stringResource(R.string.pairings_reset_title),
            message = stringResource(R.string.pairings_reset_confirm),
            confirm = stringResource(R.string.pairings_reset_action),
            onConfirm = {
                confirming = false
                onReset()
            },
            cancel = stringResource(R.string.pairings_reset_cancel),
            onCancel = { confirming = false },
            destructive = true,
        )
    }
}
