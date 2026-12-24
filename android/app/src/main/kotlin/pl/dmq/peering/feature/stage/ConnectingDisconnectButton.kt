package pl.dmq.peering.feature.stage

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The one look of Disconnect, shared by the connecting, reconnecting and paused screens so they do not drift apart. */
@Composable
internal fun ConnectingDisconnectButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.fillMaxWidth().height(46.dp),
        shape = PillShape,
        colors = ButtonDefaults.buttonColors(
            containerColor = PeeringColors.destructive,
            contentColor = PeeringColors.ink,
            disabledContainerColor = PeeringColors.destructive.copy(alpha = 0f),
            disabledContentColor = PeeringColors.ink.copy(alpha = 0f),
        ),
    ) {
        Icon(AppIcons.close, contentDescription = null)
        Text(stringResource(R.string.hub_disconnect), style = PeeringText.subheadlineSemibold, modifier = Modifier.padding(start = 8.dp))
    }
}
