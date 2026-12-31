package pl.dmq.peering.ui.nav

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import pl.dmq.peering.feature.files.ActiveTransfer
import pl.dmq.peering.feature.files.ReceivedFileCard
import pl.dmq.peering.feature.files.ReceivedFilePresenter
import pl.dmq.peering.feature.files.ReceivedFileStage
import pl.dmq.peering.feature.files.TransferToast
import pl.dmq.peering.feature.files.transferLine
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.ControllerReceivedFiles

/** What the live session puts over every screen: the running transfer, and the file the computer offered. */
@Composable
internal fun SessionOverlays(active: ActiveSession?) {
    val browser = active?.controller?.files ?: return
    val state by browser.state.collectAsState()
    val session by active.controller.state.collectAsState()
    val transfer = ActiveTransfer.of(state)
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val received = remember(active) { ReceivedFilePresenter(ControllerReceivedFiles(active.controller, active.downloads, context, scope), scope) }
    val offer by received.current.collectAsState()
    FinishOnReturn(offer?.stage == ReceivedFileStage.Saved) { received.finish() }
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxWidth().statusBarsPadding()) {
            TransferToast(received.toastTransfer(transfer), { if (!received.cancelledFromToast(it)) cancel(it, browser, active) })
            var shown by remember(active) { mutableStateOf(offer) }
            if (offer != null) shown = offer
            AnimatedVisibility(
                visible = offer != null,
                enter = slideInVertically { -it } + fadeIn(),
                exit = slideOutVertically { -it } + fadeOut(),
            ) {
                shown?.let {
                    val progress = transfer?.takeIf(ActiveTransfer::isDownload)?.let { running -> transferLine(running) }
                    val computer = (session.phase as? SessionPhase.Ready)?.hostName
                    ReceivedFileCard(it, computer, progress, received, Modifier.padding(horizontal = 12.dp, vertical = 6.dp))
                }
            }
        }
    }
}

/** The share sheet covering the app and leaving again ends the offer, so the next one shows. */
@Composable
private fun FinishOnReturn(isSaved: Boolean, finish: () -> Unit) {
    var left by remember(isSaved) { mutableStateOf(false) }
    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) { if (isSaved) left = true }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { if (isSaved && left) finish() }
}

private fun cancel(transfer: ActiveTransfer, browser: FileBrowser, active: ActiveSession) {
    if (transfer.isDownload) {
        browser.cancelDownload()
        active.downloads.discard()
    } else {
        browser.cancelUpload()
    }
}
