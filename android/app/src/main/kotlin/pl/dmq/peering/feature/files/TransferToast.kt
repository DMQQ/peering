package pl.dmq.peering.feature.files

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.size
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.session.files.FileUpload
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.theme.PeeringColors

/** A file or folder moving between this phone and the computer, as the toast over the list shows it. */
internal sealed interface ActiveTransfer {
    /** Cancel is asked of the transfer's own side. */
    data class Upload(val name: String, val percent: Int) : ActiveTransfer
    data class Download(val percent: Int) : ActiveTransfer
    data object PreparingFolder : ActiveTransfer

    companion object {
        /** The transfer to show, a download before an upload, or null when nothing is moving. */
        fun of(upload: FileUpload, download: DownloadStatus): ActiveTransfer? {
            if (download is DownloadStatus.Running) {
                return if (download.isZipping) PreparingFolder else Download(percent(download.fraction ?: 0.0))
            }
            if (upload is FileUpload.Running) return Upload(FilePath.name(upload.path), percent(upload.fraction))
            return null
        }

        private fun percent(fraction: Double): Int = (fraction * PERCENT).toInt().coerceIn(0, PERCENT)

        private const val PERCENT = 100
    }
}

/**
 * Progress of a transfer, floating over the top of the list so that it never moves the rows. It stays on screen with its
 * Cancel until the transfer ends; what the transfer came to is told by the banner in the list.
 */
@Composable
internal fun TransferToast(ui: FileListUi, presenter: FileListPresenter, modifier: Modifier = Modifier) {
    val transfer = remember(ui.upload, ui.download) { ActiveTransfer.of(ui.upload, ui.download) }
    var shown by remember { mutableStateOf<ActiveTransfer?>(null) }
    if (transfer != null) shown = transfer
    AnimatedVisibility(visible = transfer != null, modifier = modifier, enter = Motion.enter, exit = Motion.leave) {
        shown?.let { current ->
            Row(
                modifier = Modifier
                    .padding(horizontal = 12.dp, vertical = 6.dp)
                    .fillMaxWidth()
                    .clip(MaterialTheme.shapes.extraLarge)
                    .background(PeeringColors.containerHighest)
                    .padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp, color = PeeringColors.ink)
                Spacer(Modifier.width(12.dp))
                Text(
                    label(current),
                    style = MaterialTheme.typography.bodyMedium,
                    color = PeeringColors.ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                TextButton(onClick = { cancel(current, presenter) }) { Text(stringResource(R.string.files_cancel), color = PeeringColors.accent) }
            }
        }
    }
}

@Composable
private fun label(transfer: ActiveTransfer): String = when (transfer) {
    is ActiveTransfer.Upload -> stringResource(R.string.files_uploading, transfer.name, transfer.percent)
    is ActiveTransfer.Download -> stringResource(R.string.files_downloading, transfer.percent)
    ActiveTransfer.PreparingFolder -> stringResource(R.string.preview_preparing_folder)
}

private fun cancel(transfer: ActiveTransfer, presenter: FileListPresenter) = when (transfer) {
    is ActiveTransfer.Upload -> presenter.cancelUpload()
    is ActiveTransfer.Download, ActiveTransfer.PreparingFolder -> presenter.cancelDownload()
}
