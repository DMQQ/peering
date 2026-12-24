package pl.dmq.peering.ssh

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.ssh.model.SshAuthMethod
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshHostDraft
import pl.dmq.peering.ssh.model.SshKeyPair
import pl.dmq.peering.ssh.model.SshSecretChange

class EditorSecretTest {
    private val key = SshKeyPair("private", "ssh-ed25519 public")

    private fun change(method: SshAuthMethod, password: String = "", chosen: SshKeyPair? = null, keyChanged: Boolean = false) =
        SshHostDraft.secretChange(method, password, chosen, keyChanged)

    @Test
    fun `an empty password box keeps what is saved and a typed one replaces it`() {
        assertEquals(SshSecretChange.Unchanged, change(SshAuthMethod.PASSWORD))
        assertEquals(SshSecretChange.Use(SshCredential.Password("hunter2")), change(SshAuthMethod.PASSWORD, "hunter2"))
    }

    @Test
    fun `a key left alone is not saved again, a new one is, a removed one is forgotten`() {
        assertEquals(SshSecretChange.Unchanged, change(SshAuthMethod.KEY, chosen = key))
        assertEquals(SshSecretChange.Use(SshCredential.Key(key)), change(SshAuthMethod.KEY, chosen = key, keyChanged = true))
        assertEquals(SshSecretChange.Forget, change(SshAuthMethod.KEY, keyChanged = true))
    }
}
