package pl.dmq.peering.ui.wiring

import pl.dmq.peering.feature.sessionmode.ApplicationFavourites
import pl.dmq.peering.feature.sessionmode.SessionModeMemory
import pl.dmq.peering.feature.stage.CachedMacWallpapers
import pl.dmq.peering.session.agent.guard.AgentGuardStore
import pl.dmq.peering.session.files.FolderMemory
import pl.dmq.peering.session.history.LastActivityStore
import pl.dmq.peering.session.history.LaunchResume
import pl.dmq.peering.session.hosts.HostDirectory
import pl.dmq.peering.session.hosts.HostMacAddresses
import pl.dmq.peering.session.hosts.HostPictures
import pl.dmq.peering.session.hosts.RememberedLanAddresses
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.PinStore
import pl.dmq.peering.session.screen.ReportedHostSettings
import pl.dmq.peering.session.screen.dock.ApplicationUsage
import pl.dmq.peering.session.screen.dock.DockLayoutStore
import pl.dmq.peering.session.unlock.MacPasswordStore
import pl.dmq.peering.widget.lastComputer

/** What this phone keeps about one computer besides its pin, taken away together when the person forgets it. */
internal class ComputerRecords(
    private val pins: PinStore,
    private val names: HostDirectory,
    private val aliases: HostAliases,
    private val macAddresses: HostMacAddresses,
    private val addresses: List<RememberedLanAddresses>,
    private val passwords: MacPasswordStore,
    private val sessions: PersistedSessionRecords,
    private val wallpapers: CachedMacWallpapers,
    private val pictures: HostPictures,
    private val docks: DockLayoutStore,
    private val folderRecents: PreferencesFolderRecents,
    private val modes: SessionModeMemory,
    /** Holds the pinned apps and how often each app was opened. */
    private val applications: KeyValueStore,
    private val folders: FolderMemory,
    private val guard: AgentGuardStore,
    private val lastActivity: LastActivityStore,
    private val resume: LaunchResume,
    private val reportedSettings: ReportedHostSettings,
    private val clearRoutines: () -> Unit,
) {
    /** Call it once the pin is gone: the lists on screen are read again when the name goes. */
    fun erase(hostId: String) {
        val name = names.known.value[hostId]?.name
        val sharedNames = pins.hostIds().filter { it != hostId }.mapNotNull { names.known.value[it]?.name }
        if (lastComputer(sessions.records.value) == hostId) clearRoutines()

        folders.forget(hostId)
        // Earlier builds kept the Files folder under the name.
        if (name != null && name !in sharedNames) folders.forget(name)
        passwords.forget(hostId)
        addresses.forEach { it.forget(hostId) }
        docks.change { it.withPins(emptyList(), hostId) }
        folderRecents.forget(hostId)
        modes.forget(hostId)
        ApplicationFavourites(applications, hostId).clear()
        ApplicationUsage(applications, hostId).clear()
        guard.forgetCaps(hostId)
        lastActivity.forgetComputer(hostId)
        resume.forget(hostId)
        reportedSettings.forget(hostId)
        wallpapers.forget(hostId)
        pictures.forget(hostId)
        sessions.forget(hostId)
        macAddresses.forget(hostId)
        aliases.set(hostId, "")
        names.forget(hostId)
    }

    /**
     * Takes away what is kept about computers that are no longer paired: an earlier build left it behind. Unreadable pins
     * say nothing about who is paired, so nothing goes then. [inUse] are the computers with a session open, one being
     * paired right now among them.
     */
    fun eraseLeftBehind(inUse: Set<String>) {
        val known = names.known.value.keys + macAddresses.known.value.keys + sessions.records.value.map { it.hostId }
        val paired = pins.hostIds().toSet()
        if (pins.isUnreadable) return
        (known - paired - inUse).forEach(::erase)
    }
}
