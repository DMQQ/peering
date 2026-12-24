package pl.dmq.peering.feature.files

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.ToastShape

/**
 * Progress of a transfer, sliding in from the top with its Cancel. A transfer ends when the app is suspended, so the
 * person is told to stay. It keeps drawing the last transfer while it leaves.
 */
@Composable
internal fun TransferToast(transfer: ActiveTransfer?, onCancel: (ActiveTransfer) -> Unit, modifier: Modifier = Modifier) {
    var shown by remember { mutableStateOf<ActiveTransfer?>(null) }
    var isVisible by remember { mutableStateOf(false) }
    if (transfer != null) shown = transfer
    // Held a moment after the last transfer, so a run of files does not make it blink.
    LaunchedEffect(transfer != null) {
        if (transfer == null) delay(LINGER_MILLIS)
        isVisible = transfer != null
    }
    AnimatedVisibility(
        visible = isVisible,
        modifier = modifier,
        enter = slideInVertically { -it } + fadeIn(),
        exit = slideOutVertically { -it } + fadeOut(),
    ) {
        shown?.let { current -> TransferCard(current) { onCancel(current) } }
    }
}

private const val LINGER_MILLIS = 500L

@Composable
private fun TransferCard(transfer: ActiveTransfer, onCancel: () -> Unit) {
    val shape = ToastShape
    Row(
        Modifier
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .fillMaxWidth()
            .background(PeeringColors.backdrop.copy(alpha = 0.97f), shape)
            .border(1.dp, PeeringColors.ink.copy(alpha = 0.14f), shape)
            .padding(start = 16.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp, color = PeeringColors.ink)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(transferLine(transfer), style = PeeringText.footnoteMedium, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(stringResource(R.string.files_keep_open), style = PeeringText.caption, color = PeeringColors.ink.copy(alpha = 0.6f))
        }
        TextButton(onClick = onCancel) {
            Text(stringResource(R.string.files_cancel), style = PeeringText.footnoteMedium, color = PeeringColors.ink.copy(alpha = 0.8f))
        }
    }
}

@Composable
internal fun transferLine(transfer: ActiveTransfer): String = when (transfer) {
    is ActiveTransfer.Download -> transfer.percent?.let { stringResource(R.string.files_downloading_named_percent, transfer.name, it) }
        ?: stringResource(R.string.files_downloading_named, transfer.name)
    is ActiveTransfer.Zipping -> stringResource(R.string.files_zipping_named, transfer.name)
    is ActiveTransfer.Upload -> stringResource(R.string.files_sending_named, transfer.name)
    is ActiveTransfer.Folder -> folderUploadLine(transfer.progress)
}
