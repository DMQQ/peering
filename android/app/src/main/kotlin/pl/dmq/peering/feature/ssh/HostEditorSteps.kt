package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Key
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ssh.model.SshAuthMethod
import pl.dmq.peering.ssh.model.SshHostLock
import pl.dmq.peering.ssh.model.SshSetupStepState
import pl.dmq.peering.ui.kit.ControlPicker
import pl.dmq.peering.ui.kit.ControlToggle
import pl.dmq.peering.ui.kit.GuideStepRow
import pl.dmq.peering.ui.kit.GuideStepState
import pl.dmq.peering.ui.kit.LinkButton
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringShapes

/** Where it is, who signs in, how, and what stands in front of it. */
@Composable
internal fun EditorSteps(editor: HostEditorState) {
    val states = editor.stepStates().map {
        when (it) {
            SshSetupStepState.DONE -> GuideStepState.Done
            SshSetupStepState.CURRENT -> GuideStepState.Current
            SshSetupStepState.PENDING -> GuideStepState.Pending
        }
    }
    Column {
        GuideStepRow(1, states[0], stringResource(R.string.ssh_step_where)) { WhereFields(editor) }
        GuideStepRow(2, states[1], stringResource(R.string.ssh_step_who)) { WhoFields(editor) }
        GuideStepRow(3, states[2], stringResource(R.string.ssh_step_how)) { SignInFields(editor) }
        GuideStepRow(4, states[3], stringResource(R.string.ssh_step_lock), isLast = true) { LockFields(editor) }
    }
}

@Composable
private fun WhereFields(editor: HostEditorState) {
    val form = editor.form
    Box {
        Field(form.hostname, R.string.ssh_field_host, "box.example.com", KeyboardType.Uri) { editor.form = form.copy(hostname = it) }
        Field(form.port, R.string.ssh_field_port, "22", KeyboardType.Number) { typed -> editor.form = form.copy(port = typed.filter(Char::isDigit)) }
    }
}

@Composable
private fun WhoFields(editor: HostEditorState) {
    val form = editor.form
    Box {
        Field(form.username, R.string.ssh_field_user, "root", KeyboardType.Ascii) { editor.form = form.copy(username = it) }
        Field(form.name, R.string.ssh_field_name, stringResource(R.string.ssh_hint_optional), KeyboardType.Text) { editor.form = form.copy(name = it) }
    }
}

@Composable
private fun SignInFields(editor: HostEditorState) {
    Box {
        ControlPicker(
            stringResource(R.string.ssh_signin_using), Icons.Outlined.Key, editor.method, SshAuthMethod.entries,
            { stringResource(if (it == SshAuthMethod.KEY) R.string.ssh_signin_key else R.string.ssh_signin_password) },
            { editor.method = it },
        )
        if (editor.method == SshAuthMethod.PASSWORD) {
            val hint = if (editor.existing == null) R.string.ssh_password_field else R.string.ssh_password_keep
            Field(editor.password, R.string.ssh_password_field, stringResource(hint), KeyboardType.Password) { editor.password = it }
            ControlToggle(stringResource(R.string.ssh_password_remember), Icons.Outlined.Lock, editor.rememberPassword, { editor.rememberPassword = it })
        } else {
            KeyFields(editor)
        }
    }
    val footer = when {
        editor.method == SshAuthMethod.PASSWORD -> R.string.ssh_signin_password_footer
        else -> R.string.ssh_signin_key_footer
    }
    Note(stringResource(footer))
}

@Composable
private fun KeyFields(editor: HostEditorState) {
    val key = editor.key
    if (key == null) {
        LinkButton(stringResource(R.string.ssh_key_add), { editor.choosingKey = true })
        return
    }
    Text(key.algorithm, style = PeeringText.captionSemibold, color = PeeringColors.muted)
    Text(key.publicKey, style = PeeringText.caption2Monospaced, color = PeeringColors.ink, maxLines = 3)
    Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
        LinkButton(stringResource(R.string.ssh_key_replace), { editor.choosingKey = true })
        LinkButton(stringResource(R.string.ssh_key_remove), { editor.useKey(null) })
    }
}

@Composable
private fun LockFields(editor: HostEditorState) {
    val form = editor.form
    Box {
        ControlPicker(
            stringResource(R.string.ssh_lock_ask), Icons.Outlined.Lock, form.lock, SshHostLock.entries,
            {
                stringResource(
                    when (it) {
                        SshHostLock.OFF -> R.string.ssh_lock_nothing
                        SshHostLock.PASSCODE -> R.string.ssh_lock_passcode
                        SshHostLock.BIOMETRICS -> R.string.ssh_lock_device
                    },
                )
            },
            { editor.form = form.copy(lock = it) },
        )
        if (form.lock == SshHostLock.PASSCODE) {
            LinkButton(stringResource(if (editor.hasPasscode) R.string.ssh_passcode_change else R.string.ssh_passcode_set), { editor.choosingPasscode = true })
        }
    }
    val footer = when (form.lock) {
        SshHostLock.OFF -> R.string.ssh_lock_footer_off
        SshHostLock.PASSCODE -> R.string.ssh_lock_footer_passcode
        SshHostLock.BIOMETRICS -> R.string.ssh_lock_footer_device
    }
    Note(stringResource(footer))
}

/** A step's fields on one filled card. */
@Composable
private fun Box(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxWidth().background(PeeringColors.surface, peeringShapes.large).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        content = content,
    )
}

@Composable
private fun Note(text: String) {
    Text(text, style = PeeringText.caption, color = PeeringColors.muted)
}

/** Nothing typed here is corrected or capitalised: a capital in a host name is a refused connection pointing at nothing. */
@Composable
private fun Field(value: String, label: Int, hint: String, keyboard: KeyboardType, onValue: (String) -> Unit) {
    PeeringTextField(
        value, onValue, stringResource(label), Modifier.fillMaxWidth(),
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false, keyboardType = keyboard),
        placeholder = hint,
    )
}
