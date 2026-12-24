package pl.dmq.peering.feature.remote.notice

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DesktopAccessDisabled
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.notice.HostNoticeButton
import pl.dmq.peering.session.screen.notice.HostNoticeLayer
import pl.dmq.peering.session.screen.notice.LockHint
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.wire.NoticeCode

/** Dims the picture and says why it cannot be seen. Only the buttons take touches: any other one reaches the computer and wakes a sleeping display. */
@Composable
internal fun HostNoticeOverlay(layer: HostNoticeLayer, covered: Dp, onButton: (HostNoticeButton) -> Unit) {
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.72f)), contentAlignment = Alignment.Center) {
        Column(
            Modifier.padding(32.dp).padding(bottom = covered),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(icon(layer.symbol), contentDescription = null, tint = PeeringColors.ink.copy(alpha = 0.9f), modifier = Modifier.size(44.dp))
            Text(message(layer), style = PeeringText.headline, color = PeeringColors.ink, textAlign = TextAlign.Center)
            layer.hint?.let {
                val hint = if (it == LockHint.TAP_UNLOCK) R.string.notice_tap_unlock else R.string.notice_lock_elsewhere
                Text(stringResource(hint), style = PeeringText.subheadline, color = PeeringColors.ink.copy(alpha = 0.7f), textAlign = TextAlign.Center)
            }
            layer.buttons.forEach { NoticeButton(it) { onButton(it) } }
        }
    }
}

@Composable
private fun NoticeButton(button: HostNoticeButton, onClick: () -> Unit) {
    val (title, icon) = when (button) {
        HostNoticeButton.UNLOCK -> R.string.unlock_action_unlock to AppIcons.unlocked
        HostNoticeButton.ENTER_PASSWORD -> R.string.unlock_enter_password to AppIcons.key
        HostNoticeButton.SHOW_WHOLE_SCREEN -> R.string.password_prompt_show to AppIcons.display
    }
    val colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.accent, contentColor = PeeringColors.ink)
    Button(onClick, Modifier.padding(top = 6.dp), shape = PillShape, colors = colors) {
        Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
        Text(stringResource(title), style = PeeringText.subheadlineSemibold, modifier = Modifier.padding(start = 8.dp))
    }
}

/** The computer's words are English, so they show only for a code this app does not know. */
@Composable
private fun message(layer: HostNoticeLayer): String = when (layer.code) {
    NoticeCode.CaptureRecoveryFailed -> stringResource(R.string.notice_capture_failed)
    NoticeCode.ScreenRecordingDenied -> stringResource(R.string.notice_screen_recording)
    NoticeCode.ScreenLocked -> stringResource(R.string.unlock_locked_message)
    NoticeCode.DisplayDisconnected -> stringResource(R.string.notice_display_gone)
    NoticeCode.ScreenAsleep -> stringResource(R.string.notice_screen_asleep)
    NoticeCode.PromptOutsidePicture -> stringResource(R.string.password_prompt_message)
    NoticeCode.PrivacyModeFailed -> stringResource(R.string.notice_privacy_failed)
    NoticeCode.PrivacyModeUncovered -> stringResource(R.string.notice_privacy_uncovered)
    null -> layer.message
}

/** The computer names an Apple symbol. */
private fun icon(symbol: String?): ImageVector = when (symbol) {
    "lock.fill" -> Icons.Outlined.Lock
    "moon.zzz.fill" -> SessionIcons.sleep
    "key.fill" -> AppIcons.key
    "exclamationmark.triangle", "display.trianglebadge.exclamationmark" -> AppIcons.warning
    else -> Icons.Outlined.DesktopAccessDisabled
}
