package pl.dmq.peering.feature.share

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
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
import pl.dmq.peering.feature.files.FileBrowsingPort
import pl.dmq.peering.feature.files.FilesRoute
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.theme.PeeringColors

/**
 * The computer's folders with the shared documents waiting under them: pick where they go, tap Send. The folders are
 * the Files tab's own browsing, read only, and the sending is its upload, so a transfer shows the same toast and
 * failure banners. [onFinished] runs when the person leaves, or taps Done once everything has been sent.
 */
@Composable
internal fun SendSharedScreen(
    port: FileBrowsingPort,
    held: SharedUploadsState,
    onSent: (List<String>) -> Unit,
    onFinished: () -> Unit,
) {
    val state by port.state.collectAsState()
    val uploading by port.uploading.collectAsState()
    var started by remember { mutableStateOf(false) }
    var sending by remember { mutableStateOf(emptyList<String>()) }
    val action = SendAction.of(started, uploading, hasFolder = state.listing != null, preparing = held.staging > 0 || held.staged.isEmpty())
    val leave = {
        if (uploading) port.cancelUpload()
        onFinished()
    }
    BackHandler(onBack = leave)
    LaunchedEffect(started, uploading) { if (started && !uploading) onSent(sending) }

    Column(Modifier.fillMaxSize().background(PeeringColors.backdrop)) {
        Box(Modifier.weight(1f)) { FilesRoute(port, onBack = leave, picksToSave = true) }
        StageFailureLines(held.failures, Modifier.padding(horizontal = 18.dp))
        PrimaryButton(
            title = when (action) {
                SendAction.DONE -> stringResource(R.string.share_done)
                SendAction.SENDING -> stringResource(R.string.share_sending)
                SendAction.PREPARING -> stringResource(R.string.share_preparing)
                SendAction.SEND, SendAction.UNAVAILABLE -> pluralStringResource(R.plurals.share_send_here, held.staged.size, held.staged.size)
            },
            onClick = {
                if (action == SendAction.DONE) {
                    onFinished()
                } else {
                    started = true
                    sending = held.sources
                    port.upload(sending)
                }
            },
            modifier = Modifier.navigationBarsPadding().padding(horizontal = 18.dp, vertical = 12.dp),
            enabled = action == SendAction.SEND || action == SendAction.DONE,
        )
    }
}
