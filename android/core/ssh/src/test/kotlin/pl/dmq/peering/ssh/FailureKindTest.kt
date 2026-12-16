package pl.dmq.peering.ssh

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.ssh.model.SshHostDraft
import pl.dmq.peering.ssh.model.SshHostDraftProblem
import pl.dmq.peering.ssh.transport.SshFailure
import pl.dmq.peering.ssh.transport.SshFailureKind
import pl.dmq.peering.ssh.transport.SshRecovery
import pl.dmq.peering.ssh.transport.kind

class FailureKindTest {
    @Test
    fun `a failure keeps the kind its cause gave it`() {
        assertEquals(SshFailureKind.REFUSED, SshFailure.Transport("no", SshFailureKind.REFUSED).kind)
        assertEquals(SshFailureKind.OTHER, SshFailure.Transport("no").kind)
        assertEquals(SshFailureKind.TIMED_OUT, SshFailure.TimedOut().kind)
        assertEquals(SshFailureKind.SIGN_IN_REJECTED, SshFailure.AuthenticationFailed("password").kind)
        assertEquals(SshFailureKind.OTHER, SshFailure.NotConnected().kind)
    }

    @Test
    fun `a changed key offers forgetting it first and never a plain retry`() {
        val offered = SshFailureKind.HOST_KEY_CHANGED.recoveries(signsInWithKey = false)

        assertEquals(SshRecovery.FORGET_KEY, offered.first())
        assertFalse(SshRecovery.RETRY in offered)
    }

    @Test
    fun `a turned down password asks for it again and a turned down key retries as it is`() {
        assertEquals(SshRecovery.ASK_PASSWORD, SshFailureKind.SIGN_IN_REJECTED.recoveries(signsInWithKey = false).first())
        assertEquals(SshRecovery.RETRY, SshFailureKind.SIGN_IN_REJECTED.recoveries(signsInWithKey = true).first())
    }

    @Test
    fun `a name not found leads with editing since retrying a typo changes nothing`() {
        assertEquals(listOf(SshRecovery.EDIT, SshRecovery.RETRY), SshFailureKind.NAME_NOT_FOUND.recoveries(signsInWithKey = false))
    }

    @Test
    fun `every kind offers a way to edit the server`() {
        SshFailureKind.entries.forEach { assertTrue(SshRecovery.EDIT in it.recoveries(signsInWithKey = false)) }
    }

    @Test
    fun `a port outside 1 to 65535 or not a number is no port`() {
        assertEquals(22, SshHostDraft.port("22"))
        assertEquals(2222, SshHostDraft.port(" 2222 "))
        assertEquals(65535, SshHostDraft.port("65535"))
        assertNull(SshHostDraft.port("0"))
        assertNull(SshHostDraft.port("222222"))
        assertNull(SshHostDraft.port("ssh"))
        assertNull(SshHostDraft.port(""))
    }

    @Test
    fun `a complete draft has no problem`() {
        assertNull(SshHostDraft.problem("box", "root", "22", needsPasscode = false, needsKey = false))
    }

    @Test
    fun `the problem named is the first one down the form`() {
        assertEquals(SshHostDraftProblem.MISSING_HOST, SshHostDraft.problem(" ", "", "x", needsPasscode = true, needsKey = true))
        assertEquals(SshHostDraftProblem.BAD_PORT, SshHostDraft.problem("box", "", "99999", needsPasscode = true, needsKey = true))
        assertEquals(SshHostDraftProblem.MISSING_USER, SshHostDraft.problem("box", " ", "22", needsPasscode = true, needsKey = true))
        assertEquals(SshHostDraftProblem.PASSCODE_NOT_SET, SshHostDraft.problem("box", "root", "22", needsPasscode = true, needsKey = true))
        assertEquals(SshHostDraftProblem.KEY_NOT_ADDED, SshHostDraft.problem("box", "root", "22", needsPasscode = false, needsKey = true))
    }
}
