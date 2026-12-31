package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.wiring.DeviceUnlock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshHostLock
import pl.dmq.peering.ui.kit.LinkButton
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Asked before a locked server opens: its own passcode, or the device's unlock, whichever it is locked with. */
@Composable
internal fun UnlockSheet(
    host: SshHost,
    failures: Int,
    onPasscode: (String) -> Unit,
    onDevice: () -> Unit,
    onDismiss: () -> Unit,
) {
    PeeringSheet(onDismiss) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 24.dp).navigationBarsPadding(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(24.dp),
        ) {
            LockHeader(host)
            if (host.lock == SshHostLock.PASSCODE) {
                PasscodePad(
                    prompt = stringResource(if (failures > 0) R.string.ssh_passcode_wrong else R.string.ssh_passcode_hint),
                    resetKey = failures,
                    onComplete = onPasscode,
                    rejected = failures > 0,
                )
            } else {
                DeviceEntry(onDevice)
            }
            LinkButton(stringResource(R.string.ssh_cancel), onDismiss)
        }
    }
}

@Composable
private fun LockHeader(host: SshHost) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.padding(bottom = 8.dp).size(60.dp).background(PeeringColors.containerHigh, CircleShape), contentAlignment = Alignment.Center) {
            Icon(AppIcons.encrypted, stringResource(R.string.ssh_locked), tint = PeeringColors.ink, modifier = Modifier.size(22.dp))
        }
        Text(host.displayName, style = PeeringText.display(size = 22f), color = PeeringColors.ink, maxLines = 2, textAlign = TextAlign.Center)
        Text(host.detail, style = PeeringText.caption.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.muted, maxLines = 1)
    }
}

/** A phone with no screen lock has no way to answer, and says so. */
@Composable
private fun DeviceEntry(onDevice: () -> Unit) {
    val context = LocalContext.current
    val available = remember(context) { DeviceUnlock.isAvailable(context) }
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        PrimaryButton(onDevice, enabled = available) {
            Text(stringResource(R.string.ssh_unlock_with, stringResource(R.string.ssh_lock_device)))
        }
        Text(
            stringResource(if (available) R.string.ssh_device_only else R.string.ssh_no_screen_lock),
            style = PeeringText.caption, color = PeeringColors.muted, textAlign = TextAlign.Center,
        )
    }
}

/** Two entries of the same six digits; the second must match the first. */
@Composable
internal fun PasscodeSetSheet(onSet: (String) -> Unit, onDismiss: () -> Unit) {
    var first by remember { mutableStateOf<String?>(null) }
    var mismatches by remember { mutableStateOf(0) }
    PeeringSheet(onDismiss) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 24.dp).navigationBarsPadding(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Text(stringResource(R.string.ssh_lock_choose), style = PeeringText.display(size = 28f, tracking = -0.8f), color = PeeringColors.ink)
            PasscodePad(
                prompt = stringResource(
                    when {
                        first != null -> R.string.ssh_lock_again
                        mismatches > 0 -> R.string.ssh_lock_mismatch
                        else -> R.string.ssh_lock_enter
                    },
                ),
                resetKey = first to mismatches,
                onComplete = { digits ->
                    val earlier = first
                    when {
                        earlier == null -> first = digits
                        earlier == digits -> onSet(digits)
                        else -> {
                            first = null
                            mismatches++
                        }
                    }
                },
                rejected = mismatches > 0 && first == null,
            )
        }
    }
}
