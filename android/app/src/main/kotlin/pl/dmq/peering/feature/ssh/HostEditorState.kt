package pl.dmq.peering.feature.ssh

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import pl.dmq.peering.ssh.model.SshAuthMethod
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshHostDraft
import pl.dmq.peering.ssh.model.SshHostDraftProblem
import pl.dmq.peering.ssh.model.SshHostForm
import pl.dmq.peering.ssh.model.SshHostLock
import pl.dmq.peering.ssh.model.SshKeyPair
import pl.dmq.peering.ssh.model.SshSecretChange
import pl.dmq.peering.ssh.model.SshSetupStepState

/** What the editor holds while it is open. */
internal class HostEditorState(val existing: SshHost?, storedKey: SshKeyPair?, private val hadPasscode: Boolean) {
    var form by mutableStateOf(existing?.let(SshHostForm::of) ?: SshHostForm())

    // A host with a key opens on the key half, so why it asks for no password is visible without a tap.
    var method by mutableStateOf(if (storedKey != null) SshAuthMethod.KEY else SshAuthMethod.PASSWORD)
    var password by mutableStateOf("")
    var rememberPassword by mutableStateOf(true)
    var key by mutableStateOf(storedKey)
        private set

    /** A key left alone is not saved again. */
    var keyChanged by mutableStateOf(false)
        private set
    var forwards by mutableStateOf(existing?.forwards.orEmpty())
    var passcode by mutableStateOf<String?>(null)
    var choosingKey by mutableStateOf(false)
    var choosingPasscode by mutableStateOf(false)

    val hasPasscode: Boolean get() = passcode != null || hadPasscode

    fun useKey(chosen: SshKeyPair?) {
        key = chosen
        keyChanged = true
        choosingKey = false
    }

    fun problem(): SshHostDraftProblem? = SshHostDraft.problem(
        form.hostname, form.username, form.port,
        needsPasscode = form.lock == SshHostLock.PASSCODE && !hasPasscode,
        // Except a key removed on this visit, or Remove would leave Save dead.
        needsKey = method == SshAuthMethod.KEY && key == null && !keyChanged,
    )

    fun stepStates(): List<SshSetupStepState> = SshHostDraft.stepStates(
        form.hostname, form.username, form.port,
        hasSignIn = method == SshAuthMethod.PASSWORD || key != null || (existing != null && !keyChanged),
        hasLock = form.lock != SshHostLock.PASSCODE || hasPasscode,
    )

    fun result(host: SshHost): EditorResult {
        val change = SshHostDraft.secretChange(method, password, key, keyChanged)
        return EditorResult(
            host.copy(forwards = forwards),
            (change as? SshSecretChange.Use)?.credential,
            rememberPassword,
            forgetCredential = change == SshSecretChange.Forget,
            passcode = passcode.takeIf { form.lock == SshHostLock.PASSCODE },
        )
    }
}
