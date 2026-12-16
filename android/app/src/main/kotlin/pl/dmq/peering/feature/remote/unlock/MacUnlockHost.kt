package pl.dmq.peering.feature.remote.unlock

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.Dispatchers
import pl.dmq.peering.DebugLog
import pl.dmq.peering.R
import pl.dmq.peering.peeringApplication
import pl.dmq.peering.session.controller.SessionController
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.controller.SessionUiState
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.unlock.MacPasswordPurpose
import pl.dmq.peering.session.unlock.MacPasswordTyper
import pl.dmq.peering.ui.wiring.DeviceUnlock
import pl.dmq.peering.wire.CaptureSource

/**
 * Offers the password sheet when the computer reports its lock screen or a password window the picture cannot show,
 * once per lock or per prompt (see [pl.dmq.peering.session.unlock.MacUnlockGate]).
 */
@Composable
internal fun MacUnlockHost(controller: SessionController, hostId: String?, session: SessionUiState, hostName: String?) {
    val context = LocalContext.current
    val services = remember { context.peeringApplication.graph.macUnlock }
    val ready = session.phase as? SessionPhase.Ready
    LaunchedEffect(session.hostNotice, ready != null) {
        if (hostId != null && ready != null) services.coordinator.observe(session.hostNotice, hostId)
    }
    val presented by services.coordinator.presented.collectAsState()
    val purpose = presented?.takeIf { it.hostId == hostId }?.purpose ?: return
    val scope = rememberCoroutineScope()
    val title = stringResource(if (purpose == MacPasswordPurpose.Unlock) R.string.unlock_title_unlock else R.string.unlock_title_authorize)
    val model = remember(purpose) {
        MacUnlockModel(
            purpose = purpose,
            hostId = checkNotNull(hostId),
            passwords = services.passwords,
            device = deviceConfirmation(context, title),
            deviceUnlockAvailable = DeviceUnlock.isAvailable(context),
            scope = scope,
            storage = Dispatchers.IO,
            typePassword = passwordTyping(controller, purpose),
            savedPasswordFailed = { DebugLog.w("MacUnlock", { "the computer password could not be saved" }) },
        )
    }
    val route = stringResource(ready?.path.routeRes())
    MacUnlockSheet(model, UnlockSubject(hostName, route), session.hostNotice?.promptText, services.coordinator::dismiss)
}

/** Types as the keyboard does. An unlock first brings the lock screen's display into view, as it is the picture the person then watches. */
private fun passwordTyping(controller: SessionController, purpose: MacPasswordPurpose): suspend (String) -> Unit {
    val typer = MacPasswordTyper(send = { controller.send(it) })
    return { secret ->
        if (purpose == MacPasswordPurpose.Unlock) {
            typer.unlock(secret) { showLockScreen(controller) }
        } else {
            typer.authorize(secret)
        }
    }
}

internal fun showLockScreen(controller: SessionController) {
    val displayId = controller.state.value.hostNotice?.lockedDisplayID ?: return
    val lockScreen = CaptureSource.Display(displayId)
    if (controller.state.value.activeSource != lockScreen) controller.chooseSource(lockScreen)
}

private fun SessionRecord.Path?.routeRes(): Int = when (this) {
    SessionRecord.Path.RELAY -> R.string.overlay_path_relay
    SessionRecord.Path.DIRECT -> R.string.overlay_path_direct
    SessionRecord.Path.LAN, null -> R.string.unlock_route_lan
}
