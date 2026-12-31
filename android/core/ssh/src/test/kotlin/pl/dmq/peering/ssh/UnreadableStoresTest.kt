package pl.dmq.peering.ssh

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import pl.dmq.peering.session.ports.StoredRead
import pl.dmq.peering.session.testing.FakeSecretStore
import pl.dmq.peering.session.testing.FixedRandom
import pl.dmq.peering.ssh.hostkey.HostKeyGate
import pl.dmq.peering.ssh.hostkey.KnownHostsStore
import pl.dmq.peering.ssh.hostkey.OfferedHostKey
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshEndpoint
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshHostLock
import pl.dmq.peering.ssh.session.SshServers
import pl.dmq.peering.ssh.store.SshCredentialStore
import pl.dmq.peering.ssh.store.SshHostStore
import pl.dmq.peering.ssh.store.SshPasscodeStore
import pl.dmq.peering.ssh.store.SshPreviewStore
import pl.dmq.peering.ssh.transport.SshFailure

/** A sealed entry that is there and cannot be read is not an empty one, whether the Keystore refuses for now or the bytes are damaged. */
@OptIn(ExperimentalCoroutinesApi::class)
class UnreadableStoresTest {
    private enum class Cause(val apply: (FakeSecretStore, String) -> Unit) {
        KEYSTORE_REFUSES({ secrets, _ -> secrets.unreadable = StoredRead.Unreadable(permanent = false) }),
        BYTES_DO_NOT_DECODE({ secrets, key -> secrets.put(key, "not the map this build wrote".encodeToByteArray()) }),
    }

    private val endpoint = SshEndpoint("box.local", 22)
    private val other = SshEndpoint("db.local", 22)
    private val keyA = byteArrayOf(1, 2, 3)
    private val keyB = byteArrayOf(9, 8, 7)

    /** Fills a store, breaks it, and checks that [refused] neither succeeds nor changes the stored bytes. The store is reopened as after a restart. */
    private fun forEachCause(key: String, fill: (FakeSecretStore) -> Unit, refused: (FakeSecretStore) -> Unit) {
        for (cause in Cause.entries) {
            val secrets = FakeSecretStore()
            fill(secrets)
            cause.apply(secrets, key)
            val before = secrets.stored(key)
            refused(secrets)
            assertEquals(cause.name, before, secrets.stored(key))
        }
    }

    private fun pinBoth(secrets: FakeSecretStore) {
        KnownHostsStore(secrets).record(endpoint, "ssh-ed25519", keyA, 1)
        KnownHostsStore(secrets).record(other, "ssh-ed25519", keyA, 1)
    }

    @Test
    fun aKnownHostIsNotTakenForOneNeverSeenAndNothingIsChanged() = forEachCause("ssh.knownhosts", ::pinBoth) { secrets ->
        val hosts = KnownHostsStore(secrets)
        assertEquals(KnownHostsStore.Decision.Unreadable, hosts.decision(endpoint, keyA))
        assertEquals(KnownHostsStore.Decision.Unreadable, hosts.decision(endpoint, keyB))
        assertFalse(hosts.record(endpoint, "ssh-ed25519", keyB, 2))
        assertFalse(hosts.forget(endpoint))
    }

    @Test
    fun onceTheKeystoreAnswersAgainEveryKeyIsWhereItWas() {
        val secrets = FakeSecretStore().also(::pinBoth)
        val hosts = KnownHostsStore(secrets)
        secrets.unreadable = StoredRead.Unreadable(permanent = false)
        hosts.record(endpoint, "ssh-ed25519", keyB, 2)
        secrets.unreadable = null

        assertTrue(hosts.decision(other, keyA) is KnownHostsStore.Decision.Match)
        assertTrue(hosts.decision(endpoint, keyB) is KnownHostsStore.Decision.Changed)
    }

    @Test
    fun aServerWhoseKeyCannotBeCheckedIsRefusedWithoutAskingAnyone() = runTest {
        val secrets = FakeSecretStore().also(::pinBoth)
        secrets.unreadable = StoredRead.Unreadable(permanent = false)
        val gate = HostKeyGate(KnownHostsStore(secrets), { 1 }) { throw AssertionError("asked about ${it.fingerprint}") }
        try {
            gate.verify(OfferedHostKey(endpoint, "ssh-ed25519", keyB))
            fail("the connection went on")
        } catch (_: SshFailure.HostKeysUnreadable) {
        }
    }

    @Test
    fun aCredentialIsNeitherReplacedNorRemoved() = forEachCause(
        "ssh.credentials",
        { SshCredentialStore(it).save(SshCredential.Password("one"), "a") },
    ) { secrets ->
        val store = SshCredentialStore(secrets)
        assertFalse(store.save(SshCredential.Password("typed again"), "a"))
        assertFalse(store.save(SshCredential.Password("another"), "b"))
        assertFalse(store.remove("a"))
    }

    @Test
    fun aPasscodeIsNeitherStoredNorAbsentAndNothingOpensItsLock() = forEachCause(
        "ssh.passcodes",
        { SshPasscodeStore(it, FixedRandom(7)).set("111111", "a") },
    ) { secrets ->
        val store = SshPasscodeStore(secrets, FixedRandom(7))
        assertEquals(SshPasscodeStore.Presence.UNREADABLE, store.presence("a"))
        assertEquals(SshPasscodeStore.Presence.UNREADABLE, store.presence("b"))
        assertFalse(store.verify("111111", "a"))
        assertFalse(store.set("333333", "b"))
        assertFalse(store.remove("a"))
    }

    private fun TestScope.servers(secrets: FakeSecretStore) = SshServers(
        SshHostStore(secrets), SshCredentialStore(secrets), SshPasscodeStore(secrets, FixedRandom(3)),
        KnownHostsStore(secrets), SshPreviewStore(secrets), FakeTransport(), this, UnconfinedTestDispatcher(testScheduler), { 1L }, { "id" },
    )

    private val saved = SshHost("a", hostname = "a.local", username = "u", createdAt = 1)
    private val added = SshHost("b", hostname = "b.local", username = "u", createdAt = 2)

    @Test
    fun aServerAddedWhileTheListCannotBeReadJoinsTheSavedOnesOnceItCan() = runTest {
        val secrets = FakeSecretStore()
        servers(secrets).save(saved)
        secrets.unreadable = StoredRead.Unreadable(permanent = false)
        val servers = servers(secrets)
        servers.save(added)
        assertEquals(listOf(added), servers.hosts.value)

        secrets.unreadable = null
        assertEquals(listOf(saved), servers(secrets).hosts.value)
        servers.reload()
        assertEquals(listOf(saved, added), servers.hosts.value)
        assertEquals(listOf(saved, added), servers(secrets).hosts.value)
    }

    @Test
    fun aListThatCouldNotBeReadAtStartReturnsWithNothingAdded() = runTest {
        val secrets = FakeSecretStore()
        servers(secrets).save(saved)
        secrets.unreadable = StoredRead.Unreadable(permanent = false)
        val servers = servers(secrets)
        secrets.unreadable = null
        servers.reload()
        assertEquals(listOf(saved), servers.hosts.value)
    }

    @Test
    fun editingALockedServerWhosePasscodeCannotBeReadKeepsItsLock() = runTest {
        val secrets = FakeSecretStore()
        val locked = saved.copy(lock = SshHostLock.PASSCODE)
        servers(secrets).save(locked, passcode = "123456")
        secrets.put("ssh.passcodes", "damaged".encodeToByteArray())
        val servers = servers(secrets)
        servers.save(locked.copy(name = "Renamed"))
        assertEquals(SshHostLock.PASSCODE, servers.hosts.value.single().lock)
    }
}
