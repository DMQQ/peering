package pl.dmq.peering.feature.remote.unlock

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.unlock.MacPasswordPurpose
import pl.dmq.peering.session.unlock.MacUnlockPrimary
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.ControlToggle
import pl.dmq.peering.ui.kit.LinkButton
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.kit.WhiteButton
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/** What the sheet says about the computer: its name, and how this session reaches it. */
internal data class UnlockSubject(val computerName: String?, val route: String)

/**
 * A modal bottom sheet that types the computer's password: for its lock screen, or for a window on an unlocked
 * computer that asks for one. Back, a scrim tap and a drag all close it; the lock card brings it back.
 */
@Composable
internal fun MacUnlockSheet(model: MacUnlockModel, subject: UnlockSubject, promptWords: String?, onDismiss: () -> Unit) {
    val ui by model.state.collectAsState()
    LaunchedEffect(Unit) { model.load() }
    PeeringSheet(onDismiss, scrollable = true) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            UnlockHeader(ui.purpose, subject)
            if (ui.purpose == MacPasswordPurpose.Authorize) promptWords?.let { PromptWords(it) }
            if (ui.isEnteringPassword) {
                PasswordField(ui, model)
                ControlToggle(stringResource(R.string.unlock_remember), AppIcons.lockedPhone, ui.remembersPassword, model::onRememberChange)
            }
            ui.failure?.let { Text(stringResource(it.messageRes()), style = PeeringText.footnote, color = PeeringColors.muted) }
            PrimaryAction(ui, model)
            if (ui.primary == MacUnlockPrimary.UseSavedPassword) {
                LinkButton(stringResource(R.string.unlock_type_password), model::startEntering, Modifier.align(Alignment.CenterHorizontally))
            }
        }
    }
}

@Composable
private fun UnlockHeader(purpose: MacPasswordPurpose, subject: UnlockSubject) {
    val unlocking = purpose == MacPasswordPurpose.Unlock
    val name = subject.computerName ?: stringResource(R.string.unlock_this_computer)
    val status = stringResource(if (unlocking) R.string.unlock_status_locked else R.string.unlock_status_prompt, subject.route)
    Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(56.dp).clip(peeringShapes.large).background(PeeringColors.containerHighest), contentAlignment = Alignment.Center) {
            Icon(if (unlocking) AppIcons.encrypted else AppIcons.key, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(28.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(stringResource(if (unlocking) R.string.unlock_title_unlock else R.string.unlock_title_authorize), style = PeeringText.display(size = 26f, tracking = -0.7f), color = PeeringColors.ink)
            Text("$name · $status", style = PeeringText.subheadline, color = PeeringColors.muted, maxLines = 1)
        }
    }
}

/** What the computer's own dialog says, so the password is not given to something unread. */
@Composable
private fun PromptWords(words: String) {
    Text(
        words,
        style = PeeringText.subheadline,
        color = PeeringColors.ink,
        modifier = Modifier.fillMaxWidth().clip(peeringShapes.medium).background(PeeringColors.surface).padding(14.dp),
    )
}

@Composable
private fun PasswordField(ui: MacUnlockUi, model: MacUnlockModel) {
    val focus = remember { FocusRequester() }
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { focus.requestFocus() }
    PeeringTextField(
        value = ui.password,
        onValueChange = model::onPasswordChange,
        label = stringResource(R.string.unlock_password_label),
        modifier = Modifier.fillMaxWidth().focusRequester(focus),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Go),
        keyboardActions = KeyboardActions(onGo = { model.submitTyped() }),
        visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
        trailingIcon = {
            IconButton({ visible = !visible }) {
                val label = stringResource(if (visible) R.string.unlock_hide_password else R.string.unlock_show_password)
                Icon(if (visible) AppIcons.hideText else AppIcons.showText, contentDescription = label, tint = PeeringColors.muted)
            }
        },
    )
}

/** The label keeps its place while working and the spinner is laid over it, so the button never changes size. */
@Composable
private fun PrimaryAction(ui: MacUnlockUi, model: MacUnlockModel) {
    val unlocking = ui.purpose == MacPasswordPurpose.Unlock
    val label = when {
        ui.primary == MacUnlockPrimary.UseSavedPassword -> R.string.unlock_use_saved
        ui.isEnteringPassword -> if (unlocking) R.string.unlock_action_unlock else R.string.unlock_action_authorize
        else -> R.string.unlock_enter_password
    }
    WhiteButton(model::primaryAction, Modifier.fillMaxWidth().height(52.dp), enabled = ui.canSubmit || ui.isWorking) {
        Box(contentAlignment = Alignment.Center) {
            Row(Modifier.alpha(if (ui.isWorking) 0f else 1f), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(if (ui.primary == MacUnlockPrimary.UseSavedPassword) AppIcons.fingerprint else AppIcons.unlocked, contentDescription = null, modifier = Modifier.size(20.dp))
                Text(stringResource(label), style = PeeringText.subheadlineSemibold)
            }
            if (ui.isWorking) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    PeeringSpinner(color = PeeringColors.onInk)
                    Text(stringResource(if (unlocking) R.string.unlock_working_unlock else R.string.unlock_working_authorize), style = PeeringText.subheadlineSemibold)
                }
            }
        }
    }
}

private fun UnlockFailure.messageRes(): Int = when (this) {
    UnlockFailure.DeviceUnlockFailed -> R.string.unlock_failed_device
    UnlockFailure.StillLocked -> R.string.unlock_failed_locked
    UnlockFailure.StillAsking -> R.string.unlock_failed_asking
}
