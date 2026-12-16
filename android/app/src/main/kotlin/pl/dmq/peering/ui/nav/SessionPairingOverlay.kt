package pl.dmq.peering.ui.nav

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import pl.dmq.peering.feature.pairing.PairingCodePresenter
import pl.dmq.peering.feature.pairing.PairingCodeRoute
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.ui.wiring.ActiveSession
import pl.dmq.peering.ui.wiring.ControllerPairingSession

/**
 * The pairing code over whichever session screen is up. A Mac that forgot this phone asks for the code in the middle of
 * an ordinary connect, and the code the Mac shows needs somewhere to be typed: without it both ends wait for ever.
 */
@Composable
internal fun SessionPairingOverlay(active: ActiveSession, phase: SessionPhase, hostName: String?, onDisconnect: () -> Unit) {
    if (phase is SessionPhase.EnteringPairingCode) PairingOverlayBody(active, hostName, onDisconnect)
}

@Composable
private fun PairingOverlayBody(active: ActiveSession, hostName: String?, onDisconnect: () -> Unit) {
    val scope = rememberCoroutineScope()
    val presenter = remember(active) { PairingCodePresenter(ControllerPairingSession(active.controller, scope), scope) }
    Box(Modifier.fillMaxSize().pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } } }) {
        PairingCodeRoute(presenter = presenter, onFinished = onDisconnect, onScanRequested = null, hostName = hostName)
    }
}
