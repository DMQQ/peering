package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.theme.PeeringColors

/** The quiet wait for the first picture: a small spinner and the computer's name on the black. */
@Composable
internal fun PicturePlaceholder(hostName: String?, modifier: Modifier = Modifier) {
    val description = stringResource(R.string.remote_waiting_for_video)
    Column(
        modifier = modifier.padding(24.dp).semantics { contentDescription = description },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        PeeringSpinner(size = 18.dp, color = PeeringColors.muted)
        if (!hostName.isNullOrEmpty()) {
            Text(hostName, style = MaterialTheme.typography.bodySmall, color = PeeringColors.faint, textAlign = TextAlign.Center, maxLines = 1)
        }
    }
}
