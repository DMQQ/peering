package pl.dmq.peering.feature.files

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.files.FileUpload
import pl.dmq.peering.session.files.FolderUploadProgress
import pl.dmq.peering.session.files.UploadFailure
import pl.dmq.peering.ui.theme.PeeringColors

/** What is going on beside the list: a refused change, a lost link, and how an upload or download ended. A transfer under way is the toast's. */
@Composable
fun FileBanners(ui: FileListUi, presenter: FileListPresenter, modifier: Modifier = Modifier) {
    Column(modifier = modifier.fillMaxWidth()) {
        if (ui.isOffline && ui.path != null) {
            Banner(stringResource(R.string.files_offline_banner), PeeringColors.caution)
        }
        ui.changeFailure?.let { Banner(it, PeeringColors.caution, onDismiss = presenter::dismissFailures) }
        UploadBanner(ui.upload, presenter)
        ui.folderUpload?.takeIf { !it.isRunning }?.let {
            Banner(folderUploadLine(it), if (it.failed.isEmpty() && !it.isEmpty) PeeringColors.added else PeeringColors.caution, onDismiss = presenter::dismissFailures)
        }
        DownloadBanner(ui.download, presenter)
    }
}

@Composable
private fun UploadBanner(upload: FileUpload, presenter: FileListPresenter) {
    when (upload) {
        FileUpload.Idle -> Unit
        is FileUpload.Running -> Unit
        is FileUpload.Done -> Banner(stringResource(R.string.files_upload_done), PeeringColors.added, onDismiss = presenter::dismissFailures)
        is FileUpload.Failed -> Banner(
            text = when (val reason = upload.reason) {
                UploadFailure.TooLarge -> stringResource(R.string.files_upload_too_large)
                UploadFailure.Unreadable -> stringResource(R.string.files_upload_unreadable)
                UploadFailure.InvalidName -> stringResource(R.string.files_upload_invalid_name)
                is UploadFailure.Host -> reason.message
            },
            tint = PeeringColors.danger,
            onDismiss = presenter::dismissFailures,
        )
    }
}

@Composable
private fun DownloadBanner(download: DownloadStatus, presenter: FileListPresenter) {
    when (download) {
        DownloadStatus.Idle -> Unit
        is DownloadStatus.Running -> Unit
        DownloadStatus.Finished -> Banner(stringResource(R.string.preview_saved), PeeringColors.added, onDismiss = presenter::cancelDownload)
        is DownloadStatus.Failed -> Banner(
            text = when (val problem = download.problem) {
                DownloadProblem.TooLarge -> stringResource(R.string.preview_too_large)
                DownloadProblem.ShortRead -> stringResource(R.string.preview_short_read)
                DownloadProblem.Corrupt -> stringResource(R.string.preview_corrupt)
                DownloadProblem.Destination -> stringResource(R.string.preview_destination_failed)
                is DownloadProblem.Transfer -> problem.message.ifBlank { stringResource(R.string.preview_download_failed) }
            },
            tint = PeeringColors.danger,
            onDismiss = presenter::cancelDownload,
        )
    }
}

@Composable
private fun Banner(text: String, tint: Color, onDismiss: (() -> Unit)? = null) {
    Row(
        modifier = Modifier.fillMaxWidth().background(tint.copy(alpha = 0.12f)).padding(start = 16.dp).heightIn(min = 48.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(text, style = MaterialTheme.typography.bodyMedium, color = tint, modifier = Modifier.weight(1f).padding(vertical = 8.dp))
        if (onDismiss != null) {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.files_dismiss), color = tint) }
        }
    }
}

/** What a folder run says while it goes, and what it came to. */
@Composable
internal fun folderUploadLine(progress: FolderUploadProgress): String = when {
    progress.isEmpty -> stringResource(R.string.files_folder_upload_empty)
    progress.isRunning -> stringResource(R.string.files_folder_sending, progress.sent, progress.total, progress.current)
    progress.failed.isEmpty() -> stringResource(R.string.files_folder_sent, progress.sent, progress.total)
    else -> {
        val names = progress.failed.take(NAMED_FAILURES).joinToString(", ")
        val more = progress.failed.size - NAMED_FAILURES
        val rest = if (more > 0) stringResource(R.string.files_folder_more, more) else ""
        stringResource(R.string.files_folder_failed, progress.sent, progress.total, names, rest)
    }
}

private const val NAMED_FAILURES = 3
