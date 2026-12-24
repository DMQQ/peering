package pl.dmq.peering.feature.connect

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeoutOrNull
import pl.dmq.peering.R
import pl.dmq.peering.feature.pairing.PairingActions
import pl.dmq.peering.feature.pairing.PairingCodePresenter
import pl.dmq.peering.feature.pairing.PairingCodeScreen
import pl.dmq.peering.ui.theme.PeeringColors

/** What "+" adds to the column: a way to close it. */
internal class AddingMac(val onClose: () -> Unit)

/** The first-connection column, taking the code and the approval itself once [pairing] is running. */
@Composable
internal fun FirstConnectionRoute(
    state: ConnectUiState,
    actions: ConnectActions,
    pairing: PairingCodePresenter?,
    onSkip: () -> Unit,
    onPairingFinished: () -> Unit,
    onScanCodeRequested: (() -> Unit)?,
    hostName: String?,
    awaitPicture: suspend () -> Unit,
    modifier: Modifier = Modifier,
    adding: AddingMac? = null,
) {
    val inline = pairing?.let { rememberInlinePairing(it, hostName, onPairingFinished, onScanCodeRequested, awaitPicture, celebrates = adding == null) }
    fun close() {
        if (pairing != null) {
            pairing.cancel()
            onPairingFinished()
        }
        adding?.onClose?.invoke()
    }
    BackHandler(enabled = adding != null || pairing != null) {
        if (adding != null) close() else if (inline?.screen is PairingCodeScreen.Failed) onPairingFinished() else pairing?.cancel()
    }
    Box(modifier.fillMaxSize()) {
        FirstConnectionScreen(state, actions, onSkip, pairing = inline, adding = adding != null, modifier = Modifier.padding(top = if (adding != null) 48.dp else 0.dp))
        if (adding != null) {
            TextButton(onClick = ::close, modifier = Modifier.align(Alignment.TopStart).statusBarsPadding().padding(start = 8.dp)) {
                Text(stringResource(R.string.add_mac_cancel), color = PeeringColors.accent)
            }
        }
    }
}

@Composable
private fun rememberInlinePairing(
    pairing: PairingCodePresenter,
    hostName: String?,
    onFinished: () -> Unit,
    onScan: (() -> Unit)?,
    awaitPicture: suspend () -> Unit,
    celebrates: Boolean,
): InlinePairing {
    val screen by pairing.state.collectAsState()
    var waits by remember(pairing) { mutableStateOf(false) }
    LaunchedEffect(screen) {
        when (screen) {
            PairingCodeScreen.Cancelled -> onFinished()
            PairingCodeScreen.Done -> {
                if (celebrates) {
                    // Everything ticked for a beat, then the wait for the picture said out loud rather than handed to a spinner.
                    delay(CELEBRATION_MS)
                    waits = true
                    withTimeoutOrNull(PICTURE_WAIT_MS) { awaitPicture() }
                }
                onFinished()
            }
            else -> Unit
        }
    }
    val actions = remember(pairing, screen, onFinished, onScan) {
        PairingActions(
            onDigitsEntered = { digits -> pairing.submitCode(digits) },
            onCancel = pairing::cancel,
            onFinished = onFinished,
            onScan = onScan,
            deadlineMs = pairing.deadlineMs,
            scanned = pairing.scanned,
        )
    }
    return InlinePairing(screen, actions, hostName, waits)
}

private const val CELEBRATION_MS = 1_700L
private const val PICTURE_WAIT_MS = 4_000L
