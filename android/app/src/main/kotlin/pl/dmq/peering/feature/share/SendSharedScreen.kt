package pl.dmq.peering.feature.share

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.files.DestinationAction
import pl.dmq.peering.feature.files.FileBrowsingPort
import pl.dmq.peering.feature.files.FilesRoute
import pl.dmq.peering.feature.files.PlainBrowsing

/**
 * The computer's folders in the share sheet: pick where the waiting documents go and tap the action top right. The
 * browsing and the sending are the Files screens' own. [onFinished] runs when the upload ends or the person leaves.
 */
@Composable
internal fun SendSharedScreen(
    port: FileBrowsingPort,
    plain: PlainBrowsing,
    held: SharedUploadsState,
    onSent: (List<String>) -> Unit,
    onFinished: () -> Unit,
) {
    val state by port.state.collectAsState()
    val uploading by port.uploading.collectAsState()
    var started by remember { mutableStateOf(false) }
    var sending by remember { mutableStateOf(emptyList<String>()) }
    var wasUploading by remember { mutableStateOf(false) }
    val action = SendAction.of(started, uploading, hasFolder = state.listing != null, preparing = held.staging > 0 || held.staged.isEmpty())
    val leave = {
        if (uploading) port.cancelUpload()
        onFinished()
    }
    BackHandler(onBack = leave)
    LaunchedEffect(uploading) {
        if (started && uploading) wasUploading = true
        if (wasUploading && !uploading) {
            onSent(sending)
            onFinished()
        }
    }
    val title = when (action) {
        SendAction.DONE -> stringResource(R.string.share_done)
        SendAction.SENDING -> stringResource(R.string.share_sending)
        SendAction.PREPARING -> stringResource(R.string.share_preparing)
        SendAction.SEND, SendAction.UNAVAILABLE -> pluralStringResource(R.plurals.share_send_here, held.staged.size, held.staged.size)
    }
    val destination = DestinationAction(title, action.isAvailable) {
        if (action == SendAction.DONE) {
            onFinished()
        } else {
            started = true
            sending = held.sources
            port.upload(sending)
        }
    }

    Column(Modifier.fillMaxWidth().fillMaxHeight(SHEET_HEIGHT)) {
        Box(Modifier.weight(1f)) { FilesRoute(port, onBack = leave, picksToSave = true, plain = plain, destinationAction = destination) }
        StageFailureLines(held.failures, Modifier.padding(horizontal = 18.dp))
    }
}

private const val SHEET_HEIGHT = 0.92f
