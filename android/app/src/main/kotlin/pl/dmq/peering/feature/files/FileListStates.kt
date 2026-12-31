package pl.dmq.peering.feature.files

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.session.files.FolderWait
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.TonalButton
import pl.dmq.peering.ui.theme.EmptyState

/** There is no listing to show yet, or it failed: say why, and offer the one thing that might change it. */
@Composable
fun FileListMessage(ui: FileListUi, onRetry: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier = modifier.padding(horizontal = 32.dp), contentAlignment = Alignment.Center) {
        when (ui.status) {
            FileListStatus.LOADING -> Loading(ui.wait)
            FileListStatus.OFFLINE -> EmptyState(
                icon = AppIcons.wifiOff,
                title = stringResource(R.string.files_offline_title),
                body = stringResource(R.string.files_offline_body),
            )
            FileListStatus.ERROR -> EmptyState(
                icon = AppIcons.warning,
                title = stringResource(failureTitle(ui.failureKind)),
                body = failureBody(ui),
                action = { TonalButton(onClick = onRetry) { Text(stringResource(R.string.files_retry)) } },
            )
            else -> Unit
        }
    }
}

/** Nothing but the bar at first, and once it has taken a while, a calm word about why. */
@Composable
private fun Loading(wait: FolderWait?) {
    var slow by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(SLOW_LISTING_MILLIS)
        slow = true
    }
    Column(verticalArrangement = Arrangement.spacedBy(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        if (slow && wait != null) {
            EmptyState(
                icon = AppIcons.computer,
                title = stringResource(R.string.files_waiting_title),
                body = stringResource(if (wait == FolderWait.SLOW) R.string.files_waiting_slow else R.string.files_waiting_body),
            )
        }
        LinearProgressIndicator(modifier = Modifier.fillMaxWidth())
    }
}

@Composable
private fun failureBody(ui: FileListUi): String = when {
    ui.failureKind != FileFailureKind.UNANSWERED -> ui.failure.orEmpty()
    ui.deletesToTrash -> stringResource(R.string.files_unanswered)
    else -> stringResource(R.string.files_unanswered_server)
}

private fun failureTitle(kind: FileFailureKind): Int = when (kind) {
    FileFailureKind.PERMISSION_DENIED -> R.string.files_error_permission_title
    FileFailureKind.NOT_FOUND -> R.string.files_error_missing_title
    FileFailureKind.UNANSWERED, FileFailureKind.OTHER -> R.string.files_error_other_title
}

private const val SLOW_LISTING_MILLIS = 2500L
