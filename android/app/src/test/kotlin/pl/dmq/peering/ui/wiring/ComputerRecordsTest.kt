package pl.dmq.peering.ui.wiring

import android.app.Application
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import pl.dmq.peering.feature.sessionmode.ApplicationFavourites
import pl.dmq.peering.feature.sessionmode.SessionMode
import pl.dmq.peering.feature.sessionmode.SessionModeMemory
import pl.dmq.peering.feature.stage.CachedMacWallpapers
import pl.dmq.peering.feature.stage.WallpaperFiles
import pl.dmq.peering.session.agent.guard.AgentGuardStore
import pl.dmq.peering.session.files.FolderMemory
import pl.dmq.peering.session.history.LastActivity
import pl.dmq.peering.session.history.LastActivityStore
import pl.dmq.peering.session.history.LaunchResume
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.session.hosts.HostMacAddresses
import pl.dmq.peering.session.hosts.HostPictures
import pl.dmq.peering.session.hosts.PersistedHostDirectory
import pl.dmq.peering.session.hosts.RememberedLanAddresses
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.screen.ReportedHostSettings
import pl.dmq.peering.session.screen.dock.ApplicationUsage
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.session.screen.dock.DockLayoutStore
import pl.dmq.peering.session.testing.FakePinStore
import pl.dmq.peering.session.testing.FakeSecretStore
import pl.dmq.peering.session.unlock.MacPasswordStore
import pl.dmq.peering.wire.AgentSpendingCap
import pl.dmq.peering.wire.HostSettings

@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class)
class ComputerRecordsTest {
    @get:Rule val cache = TemporaryFolder()

    private val preferences = FakePreferences()
    private val writes = PreferenceWrites(DirectExecutor)
    private val store = PreferencesKeyValueStore(preferences, writes)
    private val pins = FakePinStore(mapOf("mac-kept" to byteArrayOf(1)))
    private val names = PersistedHostDirectory(store)
    private val aliases = HostAliases(store) { emptySet() }
    private val macAddresses = HostMacAddresses(store)
    private val addresses = listOf(RememberedLanAddresses(store), RememberedLanAddresses.tailnet(store), RememberedLanAddresses.hotspot(store))
    private val passwords = MacPasswordStore(FakeSecretStore())
    private val sessions = PersistedSessionRecords.load(preferences, writes)
    private val wallpaperFiles by lazy { WallpaperFiles(cache.root) }
    private val pictures = HostPictures(store)
    private val docks = DockLayoutStore(store)
    private val folderRecents = PreferencesFolderRecents(preferences)
    private val modes = SessionModeMemory(store)
    private val folders = FolderMemory(store)
    private val guard = AgentGuardStore(store)
    private val lastActivity = LastActivityStore(store)
    private val resume = LaunchResume(store)
    private val reportedSettings = ReportedHostSettings(store)
    private var routinesCleared = 0

    private val records by lazy {
        ComputerRecords(
            pins, names, aliases, macAddresses, addresses, passwords, sessions, CachedMacWallpapers(wallpaperFiles), pictures, docks,
            folderRecents, modes, store, folders, guard, lastActivity, resume, reportedSettings,
        ) { routinesCleared += 1 }
    }

    private fun fill(hostId: String, name: String, startedAt: Long) {
        names.remember(hostId, name, SessionRecord.Path.LAN)
        aliases.set(hostId, "Alias of $hostId")
        macAddresses.remember(hostId, listOf("aa:bb:cc:dd:ee:ff"))
        addresses.forEach { it.remember(hostId, PeerAddress("192.0.2.10", 7000)) }
        passwords.save("secret", hostId)
        sessions.history.begin(hostId, name, SessionRecord.Path.LAN, startedAt)
        sessions.refresh()
        wallpaperFiles.write(hostId, byteArrayOf(1, 2, 3))
        pictures.remember(hostId, "iMac19,1", isWindows = false)
        pictures.pick(hostId, ComputerFrame.MacMini)
        docks.change { it.withPins(listOf(DockLayout.PinnedApp("app", "App")), hostId) }
        for (list in listOf(hostId, "$hostId#terminal", "$hostId#chat-tab-order")) folderRecents.save(list, listOf("/work"))
        modes.remember(hostId, SessionMode.entries.first())
        ApplicationFavourites(store, hostId).toggle("app")
        ApplicationUsage(store, hostId).record("app")
        guard.setCap(hostId, "chat", AgentSpendingCap(costUSD = 5.0))
        folders.remember("/work", name)
        folders.remember("/work", hostId)
        reportedSettings.remember(hostId, HostSettings(keepMacAwake = true))
    }

    /** Every stored key or value that still names [text], so a store left out of the erase is caught once [fill] writes to it. */
    private fun traces(text: String): Set<String> =
        preferences.memory.filterValues { it != null }.filter { (key, value) -> text in key || text in value.toString() }.keys

    @Test
    fun forgettingAComputerLeavesNothingNamingItAndKeepsTheOther() {
        fill("mac-gone", "Studio-gone", startedAt = 2)
        fill("mac-kept", "Laptop", startedAt = 1)
        lastActivity.save(LastActivity(LastActivity.Kind.Chat, "chat", "mac-gone", "t", 1))
        resume.opened("mac-gone")
        val keptBefore = traces("mac-kept")
        assertTrue(traces("mac-gone").size >= 18)

        records.erase("mac-gone")

        assertEquals(emptySet<String>(), traces("mac-gone"))
        assertEquals(emptySet<String>(), traces("Studio-gone"))
        assertNull(passwords.password("mac-gone"))
        assertNull(wallpaperFiles.read("mac-gone"))
        assertEquals(1, routinesCleared)

        assertEquals(keptBefore, traces("mac-kept"))
        assertEquals("secret", passwords.password("mac-kept"))
        assertNotNull(wallpaperFiles.read("mac-kept"))
        assertEquals("/work", folders.folder("mac-kept"))
    }

    @Test
    fun foldersOfAnotherPairedComputerWithTheSameNameStay() {
        fill("mac-gone", "MacBook Pro", startedAt = 1)
        fill("mac-kept", "MacBook Pro", startedAt = 2)

        records.erase("mac-gone")

        assertEquals("/work", folders.folder("MacBook Pro"))
        assertEquals("the routines shown belong to the other computer", 0, routinesCleared)
    }

    @Test
    fun onlyAComputerNeitherPairedNorInUseIsLeftBehind() {
        fill("mac-kept", "Laptop", startedAt = 1)
        fill("mac-pairing", "Mini", startedAt = 2)
        fill("mac-gone", "Studio", startedAt = 3)

        records.eraseLeftBehind(inUse = setOf("mac-pairing"))

        assertEquals(setOf("mac-kept", "mac-pairing"), names.known.value.keys)
    }

    /** A locked phone cannot read its pins, and would otherwise lose everything about every computer. */
    @Test
    fun nothingIsLeftBehindWhileThePinsCannotBeRead() {
        fill("mac-kept", "Laptop", startedAt = 1)
        pins.isUnreadable = true

        records.eraseLeftBehind(inUse = emptySet())

        assertEquals("secret", passwords.password("mac-kept"))
        assertEquals(setOf("mac-kept"), names.known.value.keys)
    }
}
