package pl.dmq.peering.feature.remote.unlock

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import pl.dmq.peering.feature.remote.notice.HostNoticeOverlay
import pl.dmq.peering.peeringApplication
import pl.dmq.peering.session.controller.SessionController
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.controller.SessionUiState
import pl.dmq.peering.session.screen.notice.HostNoticeButton
import pl.dmq.peering.session.screen.notice.HostNoticeLayer
import pl.dmq.peering.wire.CaptureSource

/** The computer's lock, sleep or password notice, with its buttons wired to the unlock sheet and the source picker. */
@Composable
internal fun HostNoticeCards(controller: SessionController, hostId: String?, session: SessionUiState, keyboardShown: Boolean, covered: Dp) {
    val context = LocalContext.current
    val unlock = remember { context.peeringApplication.graph.macUnlock }
    val presented by unlock.coordinator.presented.collectAsState()
    if (hostId == null || session.phase !is SessionPhase.Ready) return
    val layer = HostNoticeLayer.of(session.hostNotice, session.activeSource, keyboardShown, sheetUp = presented?.hostId == hostId) ?: return
    HostNoticeOverlay(layer, covered) { button ->
        when (button) {
            // The sheet first: the keyboard checks for it, and the lock screen's focused password field would open it.
            HostNoticeButton.UNLOCK -> {
                unlock.coordinator.show(hostId)
                showLockScreen(controller)
            }
            HostNoticeButton.ENTER_PASSWORD -> unlock.coordinator.showAuthorization(hostId)
            HostNoticeButton.SHOW_WHOLE_SCREEN -> layer.displayId?.let { controller.chooseSource(CaptureSource.Display(it)) }
        }
    }
}
