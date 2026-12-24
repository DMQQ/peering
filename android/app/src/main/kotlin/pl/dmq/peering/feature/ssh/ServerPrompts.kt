package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material3.Text
import androidx.compose.foundation.background
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.sp
import pl.dmq.peering.ui.theme.peeringShapes
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ssh.session.LiveServer
import pl.dmq.peering.ssh.hostkey.HostKeyPrompt
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshKeyPair
import pl.dmq.peering.ui.kit.ControlToggle
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.LinkButton
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The first time a server is reached: its fingerprint, to check against the server itself. Only Trust or Cancel answers it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun HostKeyPromptSheet(prompt: HostKeyPrompt, onAnswer: (Boolean) -> Unit) {
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true, confirmValueChange = { it != SheetValue.Hidden })
    ModalBottomSheet(onDismissRequest = { onAnswer(false) }, sheetState = sheet, containerColor = PeeringColors.backdrop, dragHandle = null) {
        Column(Modifier.fillMaxWidth().padding(24.dp).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(18.dp)) {
            SheetBar(stringResource(R.string.ssh_new_server), stringResource(R.string.ssh_hostkey_trust), true, { onAnswer(false) }) { onAnswer(true) }
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(stringResource(R.string.ssh_hostkey_title), style = PeeringText.display(size = 22f), color = PeeringColors.ink)
                Text(stringResource(R.string.ssh_hostkey_body, prompt.endpoint.display), style = PeeringText.footnote, color = PeeringColors.muted)
            }
            Column(
                Modifier.fillMaxWidth().background(Color.Black.copy(alpha = 0.6f), peeringShapes.small).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(prompt.algorithm, style = PeeringText.captionSemibold, color = PeeringColors.muted)
                SelectionContainer {
                    Text(prompt.fingerprint, style = PeeringText.subheadline.copy(fontSize = 14.sp, fontFamily = FontFamily.Monospace), color = PeeringColors.ink)
                }
            }
        }
    }
}

/** The bar of a sheet: cancel, its title, and the one confirming word. */
@Composable
internal fun SheetBar(title: String, confirm: String, canConfirm: Boolean, onCancel: () -> Unit, onConfirm: () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        LinkButton(stringResource(R.string.ssh_cancel), onCancel)
        Text(title, style = PeeringText.headline, color = PeeringColors.ink, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
        TextButton(onClick = onConfirm, enabled = canConfirm) {
            Text(confirm, style = PeeringText.subheadlineSemibold, color = if (canConfirm) PeeringColors.accent else PeeringColors.muted)
        }
    }
}

/** The password is shown, since hiding one the user is checking against the clipboard is worse. */
@Composable
internal fun PasswordPromptSheet(host: SshHost, onConnect: (password: String, remember: Boolean) -> Unit, onDismiss: () -> Unit) {
    var password by remember { mutableStateOf("") }
    var remembered by remember { mutableStateOf(true) }
    fun connect() {
        if (password.isNotEmpty()) onConnect(password, remembered)
    }
    PeeringSheet(onDismiss) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(18.dp)) {
            SheetBar(stringResource(R.string.ssh_sign_in), stringResource(R.string.ssh_password_connect), password.isNotEmpty(), onDismiss, ::connect)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(host.displayName, style = PeeringText.display(size = 22f), color = PeeringColors.ink)
                Text(host.detail, style = PeeringText.caption.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.muted)
            }
            PeeringTextField(
                password, { password = it }, stringResource(R.string.ssh_password_field), Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, keyboardType = KeyboardType.Password, imeAction = ImeAction.Go),
                keyboardActions = KeyboardActions(onGo = { connect() }),
            )
            ControlToggle(stringResource(R.string.ssh_password_remember), Icons.Outlined.Lock, remembered, { remembered = it })
        }
    }
}

/** The line the user puts in the server's authorized_keys, for copying. */
@Composable
internal fun PublicKeySheet(key: SshKeyPair, onDismiss: () -> Unit) {
    val clipboard = LocalClipboardManager.current
    var copied by remember { mutableStateOf(false) }
    PeeringSheet(onDismiss, scrollable = true) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 18.dp).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text(stringResource(R.string.ssh_key_public), style = PeeringText.display(size = 28f, tracking = -0.8f), color = PeeringColors.ink)
            ControlsCard(key.algorithm, footer = stringResource(R.string.ssh_key_public_footer)) {
                Text(key.publicKey, style = PeeringText.caption.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.ink)
            }
            PrimaryButton(
                stringResource(if (copied) R.string.ssh_key_copied else R.string.ssh_key_copy),
                {
                    clipboard.setText(AnnotatedString(key.publicKey))
                    copied = true
                },
                Modifier.height(44.dp),
            )
        }
    }
}

@Composable
internal fun ForgetSignInDialog(host: SshHost?, onForget: () -> Unit, onKeep: () -> Unit) {
    PeeringAlert(
        title = stringResource(R.string.ssh_forget_title),
        message = stringResource(R.string.ssh_forget_body, host?.displayName ?: stringResource(R.string.ssh_this_server)),
        confirm = stringResource(R.string.ssh_forget_confirm),
        onConfirm = onForget,
        cancel = stringResource(R.string.ssh_forget_keep),
        onCancel = onKeep,
        destructive = true,
    )
}

/** Asked first because a delete takes the saved sign-in and the passcode with it, and none of that comes back. */
@Composable
internal fun DeleteServerDialog(host: SshHost, onDelete: () -> Unit, onKeep: () -> Unit) {
    PeeringAlert(
        title = stringResource(R.string.ssh_delete_title, host.displayName),
        message = stringResource(R.string.ssh_delete_body),
        confirm = stringResource(R.string.ssh_menu_delete),
        onConfirm = onDelete,
        cancel = stringResource(R.string.ssh_forget_keep),
        onCancel = onKeep,
        destructive = true,
    )
}

@Composable
internal fun EndShellDialog(shell: LiveServer, onEnd: () -> Unit, onKeep: () -> Unit) {
    PeeringAlert(
        title = stringResource(R.string.terminal_end_title, shell.host.displayName),
        message = stringResource(R.string.terminal_shell_end_detail),
        confirm = stringResource(R.string.terminal_end),
        onConfirm = onEnd,
        cancel = stringResource(R.string.terminal_keep),
        onCancel = onKeep,
        destructive = true,
    )
}
