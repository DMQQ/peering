package pl.dmq.peering.ssh

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.ssh.transport.SshFailure
import pl.dmq.peering.ssh.transport.SshRecovery
import pl.dmq.peering.ssh.transport.endedRecoveries

class EndedRecoveriesTest {
    private val rejected = SshFailure.AuthenticationFailed("password")

    @Test
    fun aRefusedSignInLeadsWithAskingAgain() {
        assertEquals(listOf(SshRecovery.ASK_PASSWORD, SshRecovery.EDIT), endedRecoveries(rejected, wasLive = false, signsInWithKey = false))
    }

    @Test
    fun aShellThatWasUpIsOnlyDialledAgain() {
        assertEquals(listOf(SshRecovery.RETRY), endedRecoveries(rejected, wasLive = true, signsInWithKey = false))
        assertEquals(listOf(SshRecovery.RETRY), endedRecoveries(null, wasLive = false, signsInWithKey = false))
    }
}
