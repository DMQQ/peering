package pl.dmq.peering.ui.nav

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.feature.files.ReceivedFileCard
import pl.dmq.peering.feature.files.ReceivedFilePresenter
import pl.dmq.peering.feature.remote.unlock.HostNoticeCards
import pl.dmq.peering.feature.remote.unlock.MacUnlockHost
import pl.dmq.peering.ui.wiring.ControllerReceivedFiles
import pl.dmq.peering.ui.wiring.ControllerSessionSearch
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.LocalFilesPanel
import pl.dmq.peering.feature.remote.PictureState
import pl.dmq.peering.feature.remote.RemoteModel
import pl.dmq.peering.feature.remote.RemoteRoute
import pl.dmq.peering.feature.remote.notice.LocalHostNotices
import pl.dmq.peering.feature.remote.search.LocalSessionSearch
import pl.dmq.peering.feature.stage.ConnectingCoverHost
import pl.dmq.peering.feature.stage.StreamPausedCard
import pl.dmq.peering.feature.stage.LocalMacWallpapers
import pl.dmq.peering.feature.stage.ReconnectProgress
import pl.dmq.peering.feature.stage.ReconnectingOverlay
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.ui.theme.FailureNotice
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.messageRes

@Composable
internal fun RemoteWithCover(
    remote: RemoteModel,
    active: ActiveSession,
    phase: SessionPhase,
    hostName: String?,
    onDisconnect: () -> Unit,
) {
    val picture by remote.state.collectAsState()
    val shownName = hostName ?: (phase as? SessionPhase.Ready)?.hostName
    val session by active.controller.state.collectAsState()
    val filesPanel = remember(active) { filesPanelFor(active) }
    val lastName = remember(active) { mutableStateOf<String?>(null) }
    shownName?.let { lastName.value = it }
    val wallpaper = active.target.hostId?.let(LocalMacWallpapers.current::cached)
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val received = remember(active) { ReceivedFilePresenter(ControllerReceivedFiles(active.controller, active.downloads, context, scope), scope) }
    val receivedFile by received.current.collectAsState()
    val search = remember(active) { ControllerSessionSearch(active) }
    Box(Modifier.fillMaxSize()) {
        val hostNotices: @Composable (Boolean, Dp) -> Unit = { keyboardShown, covered ->
            HostNoticeCards(active.controller, active.target.hostId, session, keyboardShown, covered)
        }
        CompositionLocalProvider(LocalFilesPanel provides filesPanel, LocalHostNotices provides hostNotices, LocalSessionSearch provides search) { RemoteRoute(remote) }
        Column(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 12.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            receivedFile?.let { ReceivedFileCard(it, shownName, received) }
        }
        MacUnlockHost(active.controller, active.target.hostId, session, shownName)
        ReconnectingOverlay(
            stage = session.recovery.takeIf { active.coverFinished },
            linkRecovered = phase is SessionPhase.Ready,
            reached = ReconnectProgress.reached(session.recovery, sessionReady = phase is SessionPhase.Ready, handshaking = session.handshaking),
            hostName = lastName.value,
            wallpaper = wallpaper,
            failure = session.lastFailure,
            nextAttemptAtSeconds = session.nextAttemptAtSeconds,
            onRetry = active.controller::retryNow,
            onDisconnect = onDisconnect,
        )
        StreamPausedCard(
            session = active,
            sessionReady = phase is SessionPhase.Ready && active.coverFinished,
            hasPicture = picture.pictureState != PictureState.WAITING && picture.pictureState != PictureState.STALLED && picture.pictureState != PictureState.FAILED,
            stalled = picture.pictureState != PictureState.WAITING,
            reconnecting = session.recovery != null,
            onRetry = { active.controller.retryPicture() },
            onDisconnect = onDisconnect,
        )
        ConnectingCoverHost(
            active = active,
            phase = phase,
            pictureArrived = picture.pictureState != PictureState.WAITING,
            handshaking = session.handshaking,
            hostName = shownName,
            onDismiss = onDisconnect,
            onGiveUp = onDisconnect,
        )
        if (active.coverFinished || phase is SessionPhase.Ended) SessionEndedNotice(phase)
    }
}

@Composable
private fun SessionEndedNotice(phase: SessionPhase) {
    val notice = when (phase) {
        is SessionPhase.Failed -> stringResource(phase.reason.messageRes())
        SessionPhase.Ended -> stringResource(R.string.session_ended)
        else -> null
    }
    val details = (phase as? SessionPhase.Failed)?.reason?.cause
    if (notice != null) {
        Column(
            modifier = Modifier.fillMaxSize().padding(24.dp),
            verticalArrangement = Arrangement.Bottom,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            FailureNotice(message = notice, details = details)
        }
    }
}

private fun filesPanelFor(active: ActiveSession): (@Composable (onClose: () -> Unit) -> Unit)? =
    if (active.controller.files == null) null else { onClose -> FilesScreen(active, onClose, picksToSave = true) }

