package pl.dmq.peering.ssh

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.testing.FakeSecretStore
import pl.dmq.peering.session.testing.FixedRandom
import pl.dmq.peering.ssh.hostkey.KnownHostsStore
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshHostLock
import pl.dmq.peering.ssh.model.SshPortForward
import pl.dmq.peering.ssh.session.OpenGate
import pl.dmq.peering.ssh.session.SshForwards
import pl.dmq.peering.ssh.session.SshPhase
import pl.dmq.peering.ssh.session.SshServers
import pl.dmq.peering.ssh.session.SshShellPanel
import pl.dmq.peering.ssh.store.SshCredentialStore
import pl.dmq.peering.ssh.store.SshHostStore
import pl.dmq.peering.ssh.store.SshPasscodeStore
import pl.dmq.peering.ssh.store.SshPreviewStore

@OptIn(ExperimentalCoroutinesApi::class)
class ShellsTest {
    private val secrets = FakeSecretStore()
    private val connection = FakeConnection()
    private var ids = 0
    private val host = SshHost("h1", "Box", "box.example.com", 22, "root", createdAt = 1)
    private val other = SshHost("h2", "Pi", "pi.local", 22, "root", createdAt = 2)

    private fun TestScope.servers() = SshServers(
        SshHostStore(secrets), SshCredentialStore(secrets), SshPasscodeStore(secrets, FixedRandom(3)),
        KnownHostsStore(secrets), SshPreviewStore(secrets), FakeTransport(connection), this,
        UnconfinedTestDispatcher(testScheduler), { 100 }, { "id${ids++}" },
    )

    private fun TestScope.opened(vararg hosts: SshHost): SshServers {
        val servers = servers()
        hosts.forEach {
            servers.save(it, passcode = "123456")
            servers.apply(SshCredential.Password("pw"), it, remember = true)
        }
        return servers
    }

    private fun print(text: String) = connection.shells.last().onOutput(text.toByteArray())

    @Test
    fun aSecondShellOnALockedServerDoesNotAskForTheLockAgain() = runTest {
        val locked = host.copy(lock = SshHostLock.PASSCODE)
        val servers = opened(locked)
        servers.requestOpen(locked)
        servers.submitPasscode("123456", locked)
        advanceUntilIdle()
        servers.openAnother(locked)
        advanceUntilIdle()
        assertNull(servers.gate.value)
        assertEquals(2, servers.shells(locked.id).size)
        assertEquals(servers.live.value.last().id, servers.selected.value)
        servers.closeAll()
    }

    @Test
    fun anotherShellUsesWhatTheFirstSignedInWithWhenNothingWasKept() = runTest {
        val servers = servers()
        servers.save(host)
        servers.submitPassword("once", remember = false, host = host)
        advanceUntilIdle()
        servers.openAnother(host)
        advanceUntilIdle()
        assertNull(servers.gate.value)
        assertEquals(SshCredential.Password("once"), servers.live.value.last().credential)
        servers.closeAll()
    }

    @Test
    fun closingTheShellOnScreenSelectsTheNewestOfTheRestWhicheverServerItIsOn() = runTest {
        val servers = opened(host, other)
        servers.requestOpen(host)
        servers.requestOpen(other)
        servers.openAnother(host)
        advanceUntilIdle()
        val (first, second, third) = servers.live.value.map { it.id }
        servers.select(first)
        servers.close(first)
        assertEquals(third, servers.selected.value)
        assertEquals(listOf(second, third), servers.live.value.map { it.id })
        servers.closeAll()
    }

    @Test
    fun aShellThatExitsEndsAloneAndIsDroppedOnLeaving() = runTest {
        val servers = opened(host)
        servers.requestOpen(host)
        advanceUntilIdle()
        servers.openAnother(host)
        advanceUntilIdle()
        connection.shells.last().onEnd(0)
        advanceUntilIdle()
        assertEquals(SshPhase.Ended(null), servers.live.value.last().session.phase.value)
        assertEquals(1, servers.shells(host.id).size)
        servers.leave()
        assertEquals(listOf(servers.shells(host.id).single().id), servers.live.value.map { it.id })
        assertNull(servers.selected.value)
        servers.closeAll()
    }

    @Test
    fun askingToOpenWithAPanelReturnsToTheRunningShellAndKeepsThePanel() = runTest {
        val servers = opened(host)
        servers.requestOpen(host)
        advanceUntilIdle()
        servers.leave()
        servers.requestOpen(host, SshShellPanel.PORTS)
        assertEquals(1, servers.live.value.size)
        assertEquals(servers.live.value.single().id, servers.selected.value)
        assertEquals(SshShellPanel.PORTS, servers.takePendingPanel())
        assertNull(servers.takePendingPanel())
        servers.closeAll()
    }

    @Test
    fun leavingKeepsTheLastLinesForTheCardAndDeletingForgetsThem() = runTest {
        val servers = opened(host)
        servers.requestOpen(host)
        advanceUntilIdle()
        print("one\r\ntwo\r\n\r\nthree\r\nfour\r\nfive $ ")
        advanceUntilIdle()
        servers.leave()
        assertEquals(listOf("two", "three", "four", "five $"), servers.previews.value[host.id]?.map { it.trimEnd() })
        assertEquals(servers.previews.value, SshPreviewStore(secrets).all())
        servers.delete(host)
        assertTrue(servers.previews.value.isEmpty())
        servers.closeAll()
    }

    @Test
    fun aLockedServersScreenIsNeverKept() = runTest {
        val locked = host.copy(lock = SshHostLock.PASSCODE)
        SshPreviewStore(secrets).save(listOf("old"), locked.id)
        val servers = opened(locked)
        servers.requestOpen(locked)
        servers.submitPasscode("123456", locked)
        advanceUntilIdle()
        print("secret")
        advanceUntilIdle()
        servers.leave()
        assertTrue(SshPreviewStore(secrets).all().isEmpty())
        servers.closeAll()
    }

    @Test
    fun refusedPasswordsAreAskedForAgain() = runTest {
        val servers = opened(host)
        servers.requestOpen(host)
        advanceUntilIdle()
        servers.recover(servers.live.value.single().id, pl.dmq.peering.ssh.transport.SshRecovery.ASK_PASSWORD)
        assertEquals(OpenGate.NeedsPassword(servers.hosts.value.single()), servers.gate.value)
        assertTrue(servers.live.value.isEmpty())
    }

    @Test
    fun aTunnelMovesToAnotherShellsConnectionWhenItsOwnEnds() {
        val first = FakeConnection()
        val second = FakeConnection()
        val forwards = SshForwards()
        forwards.attach(first)
        forwards.start(SshPortForward("f", localPort = 8080, remoteHost = "db", remotePort = 5432))
        forwards.attach(second)
        forwards.detach(first)
        assertEquals(listOf(Triple(8080, "db", 5432)), second.forwarded)
        forwards.detach(second)
        assertEquals(pl.dmq.peering.ssh.session.ForwardStatus.Stopped, forwards.status.value["f"])
    }
}
