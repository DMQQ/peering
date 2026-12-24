package pl.dmq.peering.ui.wiring

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import pl.dmq.peering.feature.remote.search.SearchPlaces
import pl.dmq.peering.feature.remote.search.SessionSearchPort
import pl.dmq.peering.session.connection.HostCapability
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.controller.searchFiles
import pl.dmq.peering.session.files.FileSearch
import pl.dmq.peering.session.screen.search.SearchChat

/** Search over the live session's chats, terminals and file browser. */
internal class ControllerSessionSearch(private val active: ActiveSession) : SessionSearchPort {
    private val controller = active.controller

    override val places: Flow<SearchPlaces> = combine(
        controller.agentChat?.state?.map { state -> state.sessions.map { SearchChat(it.id, it.title, it.info.directory) } } ?: flowOf(emptyList()),
        controller.terminals?.state?.map { state -> state.tabs.map { it.id to it.name } } ?: flowOf(emptyList()),
        ::SearchPlaces,
    )

    override fun refreshPlaces() {
        controller.agentChat?.list()
        controller.terminals?.attach()
    }

    override val fileSearch: Flow<FileSearch?> = controller.files?.state?.map { it.search } ?: flowOf(null)

    override val canSearchFiles: Boolean
        get() = (controller.state.value.phase as? SessionPhase.Ready)?.capabilities?.contains(HostCapability.SearchesFiles) == true

    override fun searchFiles(query: String) {
        controller.searchFiles(query)
    }

    override fun openChat(id: String) {
        controller.agentChat?.select(id)
        active.hubRequest = HubRequest.CHAT
    }

    override fun openTerminal(id: String) {
        controller.terminals?.select(id)
        active.hubRequest = HubRequest.TERMINAL
    }

    override fun openFile(path: String, isDirectory: Boolean) {
        val browser = controller.files ?: return
        if (isDirectory) browser.list(path) else browser.preview(path)
    }
}
