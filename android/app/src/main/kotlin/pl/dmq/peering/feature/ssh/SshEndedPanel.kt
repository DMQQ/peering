package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.GppMaybe
import androidx.compose.material.icons.outlined.Key
import androidx.compose.material.icons.outlined.KeyOff
import androidx.compose.material.icons.outlined.ManageAccounts
import androidx.compose.material.icons.outlined.Power
import androidx.compose.material.icons.outlined.Refresh
import androidx.compose.material.icons.outlined.WifiOff
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ssh.model.SshAuthMethod
import pl.dmq.peering.ssh.transport.SshFailure
import pl.dmq.peering.ssh.transport.SshFailureKind
import pl.dmq.peering.ssh.transport.SshRecovery
import pl.dmq.peering.ssh.transport.endedRecoveries
import pl.dmq.peering.ssh.transport.kind
import pl.dmq.peering.ui.kit.LinkButton
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/**
 * What went wrong in words, one way on, and any other as a quiet link. [compact] sits under a log, where it gives up
 * its icon so what the shell last said stays readable.
 */
@Composable
internal fun SshEndedPanel(
    failure: SshFailure?,
    wasLive: Boolean,
    method: SshAuthMethod,
    compact: Boolean,
    onRecover: (SshRecovery) -> Unit,
    modifier: Modifier = Modifier,
) {
    var confirmingForget by remember { mutableStateOf(false) }
    val recoveries = endedRecoveries(failure, wasLive, signsInWithKey = method == SshAuthMethod.KEY)
    val act = { recovery: SshRecovery -> if (recovery == SshRecovery.FORGET_KEY) confirmingForget = true else onRecover(recovery) }
    Column(
        modifier.widthIn(max = 420.dp).padding(horizontal = 28.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 24.dp),
    ) {
        Description(failure.takeUnless { wasLive }, failure, method, compact)
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            recoveries.firstOrNull()?.let { first ->
                PrimaryButton({ act(first) }, Modifier.fillMaxWidth().height(48.dp)) {
                    Icon(recoveryIcon(first), null, Modifier.padding(end = 8.dp).size(18.dp))
                    Text(stringResource(recoveryLabel(first, wasLive)))
                }
            }
            recoveries.drop(1).forEach { LinkButton(stringResource(recoveryLabel(it, wasLive)), { act(it) }) }
        }
    }
    if (confirmingForget) {
        PeeringAlert(
            title = stringResource(R.string.ssh_recovery_forget_title),
            message = stringResource(R.string.ssh_recovery_forget_body),
            confirm = stringResource(R.string.ssh_recovery_forget_confirm),
            onConfirm = { confirmingForget = false; onRecover(SshRecovery.FORGET_KEY) },
            cancel = stringResource(R.string.ssh_cancel),
            onCancel = { confirmingForget = false },
            destructive = true,
        )
    }
}

/** [fresh] is the failure of a shell that never came up, which names the panel; [failure] words the reason either way. */
@Composable
private fun Description(fresh: SshFailure?, failure: SshFailure?, method: SshAuthMethod, compact: Boolean) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (!compact) {
            Box(Modifier.padding(bottom = 10.dp).size(96.dp).background(PeeringColors.containerHigh, CircleShape), contentAlignment = Alignment.Center) {
                Icon(failureIcon(fresh?.kind), null, tint = PeeringColors.ink, modifier = Modifier.size(40.dp))
            }
        }
        Text(
            stringResource(recoveryTitle(fresh?.kind)),
            style = PeeringText.display(size = if (compact) 20f else 34f),
            color = PeeringColors.ink,
            textAlign = TextAlign.Center,
        )
        if (failure is SshFailure.HostKeyChanged && !compact) {
            ChangedKeyCard(failure)
        } else if (failure != null) {
            SelectionContainer {
                Text(failureText(failure, method), style = if (compact) PeeringText.footnote else PeeringText.body, color = PeeringColors.muted, textAlign = TextAlign.Center)
            }
        }
    }
}

private fun recoveryTitle(kind: SshFailureKind?): Int = when (kind) {
    null -> R.string.terminal_shell_ended
    SshFailureKind.NAME_NOT_FOUND -> R.string.ssh_recovery_name_not_found
    SshFailureKind.REFUSED -> R.string.ssh_recovery_refused
    SshFailureKind.UNREACHABLE -> R.string.ssh_recovery_unreachable
    SshFailureKind.TIMED_OUT -> R.string.ssh_recovery_timed_out
    SshFailureKind.SIGN_IN_REJECTED -> R.string.ssh_recovery_sign_in_rejected
    SshFailureKind.HOST_KEY_CHANGED -> R.string.ssh_changed_title
    SshFailureKind.HOST_KEY_REJECTED -> R.string.ssh_recovery_key_rejected
    SshFailureKind.OTHER -> R.string.ssh_recovery_other
}

private fun failureIcon(kind: SshFailureKind?): ImageVector = when (kind) {
    null -> Icons.Outlined.Power
    SshFailureKind.HOST_KEY_CHANGED, SshFailureKind.HOST_KEY_REJECTED -> Icons.Outlined.GppMaybe
    SshFailureKind.SIGN_IN_REJECTED -> Icons.Outlined.ManageAccounts
    else -> Icons.Outlined.WifiOff
}

private fun recoveryLabel(recovery: SshRecovery, wasLive: Boolean): Int = when (recovery) {
    SshRecovery.RETRY -> if (wasLive) R.string.terminal_reconnect else R.string.ssh_recovery_retry
    SshRecovery.ASK_PASSWORD -> R.string.ssh_recovery_sign_in_again
    SshRecovery.FORGET_KEY -> R.string.ssh_recovery_forget_key
    SshRecovery.EDIT -> R.string.ssh_recovery_edit
}

private fun recoveryIcon(recovery: SshRecovery): ImageVector = when (recovery) {
    SshRecovery.RETRY -> Icons.Outlined.Refresh
    SshRecovery.ASK_PASSWORD -> Icons.Outlined.Key
    SshRecovery.FORGET_KEY -> Icons.Outlined.KeyOff
    SshRecovery.EDIT -> Icons.Outlined.Edit
}
