package pl.dmq.peering.feature.remote.search

import pl.dmq.peering.feature.remote.HubEntry
import pl.dmq.peering.feature.remote.InstalledApplication
import pl.dmq.peering.feature.remote.RemoteActions
import pl.dmq.peering.feature.remote.RemoteModel
import pl.dmq.peering.feature.remote.SessionPanel
import pl.dmq.peering.feature.remote.SessionScreenState
import pl.dmq.peering.feature.remote.SourcesPresenter
import pl.dmq.peering.feature.remote.dock.shownApplicationOf
import pl.dmq.peering.session.screen.search.SearchAction
import pl.dmq.peering.session.screen.search.SearchEntry
import pl.dmq.peering.session.screen.search.SearchOpening
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.SetCaptureSource
import pl.dmq.peering.wire.SwitchToSpace

/** Carries out a picked entry. */
internal class SearchPerformer(
    private val model: RemoteModel,
    private val sources: SourcesPresenter,
    private val actions: RemoteActions,
    private val screen: SessionScreenState,
    private val port: SessionSearchPort?,
    /** Asks which window of an app to show, and says whether it did: true when it has more than one. */
    private val askWhichWindow: (bundleIdentifier: String) -> Boolean,
) {
    /** Returns what the "Opening" note waits for, or null for a pick that shows at once. */
    fun perform(entry: SearchEntry): SearchOpening? {
        when (val action = entry.action) {
            is SearchAction.Raise -> return raise(entry, action)
            is SearchAction.Launch -> return launch(entry, action.bundleIdentifier)
            is SearchAction.Show -> return show(action.source)
            is SearchAction.Desktop -> showDesktop(action.displayId, action.index)
            is SearchAction.OpenChat -> openHub { it.openChat(action.sessionId) }
            is SearchAction.OpenTerminal -> openHub { it.openTerminal(action.sessionId) }
            is SearchAction.Press -> actions.sendKey(action.keyCode, action.modifiers)
            is SearchAction.File -> {
                port?.openFile(action.path, action.isDirectory)
                screen.showPanel(SessionPanel.FILES)
            }
            SearchAction.Quit -> screen.quitAsked = true
            SearchAction.Lock -> actions.lock()
        }
        return null
    }

    fun isLaunching(bundleIdentifier: String): Boolean = sources.isLaunching(bundleIdentifier, shownApplication())

    private fun raise(entry: SearchEntry, action: SearchAction.Raise): SearchOpening? {
        val bundle = action.bundleIdentifier ?: return show(action.source)
        return launch(entry, bundle)
    }

    private fun launch(entry: SearchEntry, bundleIdentifier: String): SearchOpening? {
        // A pick that asks which window has nothing to wait for yet.
        if (askWhichWindow(bundleIdentifier)) return null
        sources.launch(InstalledApplication(bundleIdentifier, entry.item.title, entry.iconData), shownApplication())
        return SearchOpening.Application(bundleIdentifier)
    }

    private fun show(source: CaptureSource): SearchOpening {
        model.commands.send(SetCaptureSource(source))
        return SearchOpening.Source(source.stableId)
    }

    private fun showDesktop(displayId: Long, index: Int) {
        model.commands.send(SwitchToSpace(displayId, index))
        val display = CaptureSource.Display(displayId)
        if (model.state.value.chosenSource != display) model.commands.send(SetCaptureSource(display))
    }

    private fun openHub(select: (SessionSearchPort) -> Unit) {
        port?.let(select) ?: return
        model.onHubEntry(HubEntry.HUB)
    }

    private fun shownApplication(): String? = model.state.value.let { shownApplicationOf(it.catalog, it.chosenSource) }
}
