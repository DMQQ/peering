package pl.dmq.peering.feature.remote.unlock

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.PasswordPromptNotice
import pl.dmq.peering.peeringApplication
import pl.dmq.peering.session.controller.SessionController
import pl.dmq.peering.session.controller.SessionUiState
import pl.dmq.peering.session.unlock.MacUnlockGate
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PanelShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.CaptureSource

/**
 * What the computer's lock or password window leaves on the session screen once its sheet is closed: a card that
 * opens the sheet again. While the sheet is up it says the same thing, so the card steps aside.
 */
@Composable
internal fun HostNoticeCards(controller: SessionController, hostId: String?, session: SessionUiState) {
    val context = LocalContext.current
    val unlock = remember { context.peeringApplication.graph.macUnlock }
    val presented by unlock.coordinator.presented.collectAsState()
    if (hostId == null || presented?.hostId == hostId) return
    val notice = session.hostNotice
    if (MacUnlockGate.isLocked(notice)) {
        LockedNotice { unlock.coordinator.show(hostId); showLockScreen(controller) }
    } else {
        session.passwordPromptDisplayId?.let { display ->
            PasswordPromptNotice(
                onEnterPassword = { unlock.coordinator.showAuthorization(hostId) },
                onShowWholeDisplay = { controller.chooseSource(CaptureSource.Display(display)) },
                hostWords = session.passwordPromptText,
            )
        }
    }
}

@Composable
private fun LockedNotice(onUnlock: () -> Unit) {
    Column(Modifier.fillMaxWidth().sessionSurface(PanelShape).padding(14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(stringResource(R.string.unlock_locked_message), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
        Text(stringResource(R.string.unlock_locked_hint), style = PeeringText.footnote, color = PeeringColors.muted)
        PrimaryButton(stringResource(R.string.unlock_action_unlock), onUnlock, Modifier.height(42.dp))
    }
}
