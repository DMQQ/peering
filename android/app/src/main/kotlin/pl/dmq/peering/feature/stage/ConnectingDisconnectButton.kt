package pl.dmq.peering.feature.stage

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.height
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** A way out for someone who changed their mind, in view from the first second of a connection and not only once the attempt turns slow. */
@Composable
internal fun ConnectingDisconnectButton(onClick: () -> Unit, modifier: Modifier = Modifier) {
    Button(
        onClick = onClick,
        modifier = modifier.height(46.dp),
        shape = PillShape,
        contentPadding = PaddingValues(horizontal = 28.dp),
        colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.destructive, contentColor = PeeringColors.ink),
    ) {
        Text(stringResource(R.string.hub_disconnect), style = PeeringText.subheadlineSemibold)
    }
}
