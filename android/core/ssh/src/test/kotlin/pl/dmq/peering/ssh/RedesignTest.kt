package pl.dmq.peering.ssh

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.testing.FakeSecretStore
import pl.dmq.peering.ssh.hostkey.HostKeyGate
import pl.dmq.peering.ssh.hostkey.KnownHostsStore
import pl.dmq.peering.ssh.hostkey.OfferedHostKey
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshHostDraft
import pl.dmq.peering.ssh.model.SshScreenTail
import pl.dmq.peering.ssh.model.SshSetupStepState.CURRENT
import pl.dmq.peering.ssh.model.SshSetupStepState.DONE
import pl.dmq.peering.ssh.model.SshSetupStepState.PENDING
import pl.dmq.peering.ssh.session.SshConnectStage
import pl.dmq.peering.ssh.session.SshSession
import pl.dmq.peering.ssh.transport.SshConnectRequest
import pl.dmq.peering.ssh.transport.SshConnection
import pl.dmq.peering.ssh.transport.SshTransport

@OptIn(ExperimentalCoroutinesApi::class)
class RedesignTest {
    private fun steps(hostname: String, username: String, port: String = "22", hasSignIn: Boolean = true) =
        SshHostDraft.stepStates(hostname, username, port, hasSignIn, hasLock = true)

    @Test
    fun theFirstUnfinishedStepIsCurrent() {
        assertEquals(listOf(CURRENT, PENDING, PENDING, PENDING), steps("", ""))
        assertEquals(listOf(DONE, CURRENT, PENDING, PENDING), steps("box", " "))
        assertEquals(CURRENT, steps("box", "root", port = "0").first())
        assertEquals(listOf(DONE, DONE, CURRENT, PENDING), steps("box", "root", hasSignIn = false))
        assertEquals(listOf(DONE, DONE, DONE, DONE), steps("box", "root"))
    }

    @Test
    fun theScreenTailKeepsTheLastLinesThatSaySomethingAndCutsLongOnes() {
        assertEquals(listOf("b", "c", "d", "e"), SshScreenTail.lines(listOf("a", "b", "", "c", "d", "e", "  ")))
        assertEquals(SshScreenTail.WIDTH, SshScreenTail.lines(listOf("x".repeat(200))).single().length)
        assertEquals(emptyList<String>(), SshScreenTail.lines(listOf("", "   ")))
    }

    @Test
    fun theStageMovesFromReachingToSigningInToOpeningTheShell() = runTest {
        val gate = HostKeyGate(KnownHostsStore(FakeSecretStore()), { 0 }) { true }
        val seen = mutableListOf<SshConnectStage>()
        lateinit var session: SshSession
        val transport = object : SshTransport {
            override fun connect(request: SshConnectRequest, gate: HostKeyGate): SshConnection {
                seen += session.stage.value
                runBlocking { gate.verify(OfferedHostKey(request.endpoint, "ssh-ed25519", byteArrayOf(1))) }
                seen += session.stage.value
                return FakeConnection()
            }
        }
        session = SshSession(SshHost("a", hostname = "h", username = "u"), SshCredential.Password("pw"), transport, gate, this, UnconfinedTestDispatcher(testScheduler))
        session.connect()
        advanceUntilIdle()
        seen += session.stage.value
        assertEquals(listOf(SshConnectStage.REACHING, SshConnectStage.SIGNING_IN, SshConnectStage.OPENING_SHELL), seen)
        session.close()
    }
}
