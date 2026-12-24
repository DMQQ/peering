package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshHostDraftProblem
import pl.dmq.peering.ssh.model.SshHostFormReading
import pl.dmq.peering.ssh.model.SshKeyPair
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** What saving the editor asks for beyond the server itself. A null [credential] leaves what is saved as it is. */
internal class EditorResult(
    val host: SshHost,
    val credential: SshCredential?,
    val rememberPassword: Boolean,
    val forgetCredential: Boolean,
    val passcode: String?,
)

/** One screen for adding and editing, in four short steps and the port forwards. */
@Composable
internal fun HostEditorSheet(
    existing: SshHost?,
    storedKey: SshKeyPair?,
    hasPasscode: Boolean,
    newId: () -> String,
    onSave: (EditorResult) -> Unit,
    onDismiss: () -> Unit,
) {
    val editor = remember { HostEditorState(existing, storedKey, hasPasscode) }
    val reading = editor.form.reading(existing, newId) { System.currentTimeMillis() }
    val problem = editor.problem()
    val canSave = problem == null && reading is SshHostFormReading.Valid
    val confirm = stringResource(if (existing == null) R.string.ssh_add_confirm else R.string.ssh_save)

    PeeringSheet(onDismiss, scrollable = true) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 18.dp).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            SheetBar("", confirm, canSave, onDismiss) {
                (reading as? SshHostFormReading.Valid)?.let { onSave(editor.result(it.host)) }
            }
            Text(
                stringResource(if (existing == null) R.string.ssh_editor_add_title else R.string.ssh_editor_edit_title),
                style = PeeringText.display(size = 34f, tracking = -1f), color = PeeringColors.ink,
            )
            Text(stringResource(R.string.ssh_editor_subtitle), style = PeeringText.subheadline, color = PeeringColors.muted)
            EditorSteps(editor)
            ForwardsCard(editor.forwards, { editor.forwards = it })
            // Only once something is typed: a form that scolds before the first keystroke reads as an error on arrival.
            draftSentence(problem, reading)?.takeIf { editor.form.hostname.isNotEmpty() || editor.form.username.isNotEmpty() }?.let {
                Text(it, style = PeeringText.caption, color = PeeringColors.caution)
            }
        }
    }
    if (editor.choosingKey) {
        KeySheet(onUse = { editor.useKey(it) }, onDismiss = { editor.choosingKey = false })
    }
    if (editor.choosingPasscode) {
        PasscodeSetSheet(
            onSet = {
                editor.passcode = it
                editor.choosingPasscode = false
            },
            onDismiss = { editor.choosingPasscode = false },
        )
    }
}

/** The one thing to fix first, in the order the form shows its fields; a host name that is not one comes after the draft's own problems. */
@Composable
private fun draftSentence(problem: SshHostDraftProblem?, reading: SshHostFormReading): String? = when (problem) {
    SshHostDraftProblem.MISSING_HOST -> stringResource(R.string.ssh_error_host_empty)
    SshHostDraftProblem.BAD_PORT -> stringResource(R.string.ssh_error_port)
    SshHostDraftProblem.MISSING_USER -> stringResource(R.string.ssh_error_user)
    SshHostDraftProblem.PASSCODE_NOT_SET -> stringResource(R.string.ssh_error_passcode_needed)
    SshHostDraftProblem.KEY_NOT_ADDED -> stringResource(R.string.ssh_error_key_needed)
    null -> (reading as? SshHostFormReading.Invalid)?.errors?.firstOrNull()?.let { hostErrorText(it) }
}
