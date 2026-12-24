package pl.dmq.peering.ui.nav

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.share.SendSharedScreen
import pl.dmq.peering.feature.share.SendStage
import pl.dmq.peering.feature.share.ShareReconnect
import pl.dmq.peering.feature.share.SharePhase
import pl.dmq.peering.feature.share.SharedUploads
import pl.dmq.peering.feature.share.SharedWaitingBanner
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.rememberFileBrowsing
import pl.dmq.peering.ui.wiring.rememberPlainBrowsing

/**
 * What the app puts over its screens while documents shared from another app are held: the computer's folders once one
 * is connected, a note until then, and while the last used computer is being dialled for the share, that and a Cancel.
 */
@Composable
internal fun SharedFilesHost(
    uploads: SharedUploads,
    reconnect: ShareReconnect,
    hostName: (String) -> String?,
    endSession: () -> Unit,
    active: ActiveSession?,
) {
    val held by uploads.state.collectAsState()
    val dialled by reconnect.hostId.collectAsState()
    LaunchedEffect(held.isEmpty) { if (held.isEmpty) reconnect.finish() }
    if (held.isEmpty) return
    val phase = active?.controller?.state?.collectAsState()?.value?.phase
    val browser = active?.controller?.files
    val stage = SendStage.of(
        waiting = held.waiting,
        computerReady = phase is SessionPhase.Ready,
        canBrowseFiles = browser != null,
        dialling = SharePhase.dialling(dialled, phase),
        dialFailed = SharePhase.dialFailed(dialled, phase),
    )
    Box(Modifier.fillMaxSize()) {
        if (stage == SendStage.CHOOSING && active != null && browser != null) {
            val port = rememberFileBrowsing(active, browser)
            val plain = rememberPlainBrowsing(active)
            PeeringSheet(onDismiss = {
                if (port.uploading.value) port.cancelUpload()
                uploads.discard()
            }) {
                SendSharedScreen(port, plain, held, onSent = uploads::deleteFiles, onFinished = uploads::discard)
            }
        } else {
            val banner = bannerFor(stage, held.waiting, dialled?.let(hostName), onDiscard = uploads::discard, onCancel = { reconnect.cancel(endSession) })
            SharedWaitingBanner(banner.message, held.failures, banner.actionLabel, banner.onAction, Modifier.align(Alignment.TopCenter))
        }
    }
}

private class BannerContent(val message: String, val actionLabel: String, val onAction: () -> Unit)

@Composable
private fun bannerFor(stage: SendStage, count: Int, computer: String?, onDiscard: () -> Unit, onCancel: () -> Unit): BannerContent {
    val name = computer ?: stringResource(R.string.share_your_computer)
    return when (stage) {
        SendStage.CONNECTING -> BannerContent(pluralStringResource(R.plurals.share_connecting, count, name, count), stringResource(R.string.share_cancel), onCancel)
        SendStage.CONNECT_FAILED -> BannerContent(stringResource(R.string.share_connect_failed, name), stringResource(R.string.share_discard), onDiscard)
        SendStage.NONE -> BannerContent(stringResource(R.string.share_nothing_ready), stringResource(R.string.share_dismiss), onDiscard)
        else -> BannerContent(pluralStringResource(R.plurals.share_waiting, count, count), stringResource(R.string.share_discard), onDiscard)
    }
}
