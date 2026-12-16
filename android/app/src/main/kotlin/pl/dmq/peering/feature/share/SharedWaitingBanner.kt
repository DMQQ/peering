package pl.dmq.peering.feature.share

import android.text.format.Formatter
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.files.TransferLimits
import pl.dmq.peering.ui.kit.LinkButton
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Shared files are held and no computer is connected yet, or none could be prepared: [message] says which, [failures] says why a file was left out, and the action answers it. */
@Composable
internal fun SharedWaitingBanner(
    message: String,
    failures: List<StageFailure>,
    actionLabel: String,
    onAction: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier
            .statusBarsPadding()
            .padding(12.dp)
            .fillMaxWidth()
            .background(PeeringColors.backdrop, MaterialTheme.shapes.large)
            .background(PeeringColors.surface, MaterialTheme.shapes.large)
            .padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f).padding(vertical = 8.dp)) {
            Text(message, style = PeeringText.subheadline, color = PeeringColors.ink)
            StageFailureLines(failures)
        }
        LinkButton(actionLabel, onAction)
    }
}

/** One line per document that could not be copied, worded for why. */
@Composable
internal fun StageFailureLines(failures: List<StageFailure>, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    failures.forEach { failure ->
        Text(
            when (failure.reason) {
                StageFailureReason.UNREADABLE -> stringResource(R.string.share_failed_unreadable, failure.name)
                StageFailureReason.TOO_LARGE ->
                    stringResource(R.string.share_failed_too_large, failure.name, Formatter.formatShortFileSize(context, TransferLimits.MAXIMUM_PHONE_UPLOAD_BYTES))
                StageFailureReason.NO_ROOM -> stringResource(R.string.share_failed_no_room, failure.name)
            },
            style = PeeringText.caption,
            color = PeeringColors.caution,
            modifier = modifier.padding(top = 4.dp),
        )
    }
}
