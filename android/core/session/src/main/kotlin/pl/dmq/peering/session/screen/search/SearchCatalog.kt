package pl.dmq.peering.session.screen.search

import pl.dmq.peering.wire.Modifiers

/** Builds the entries, in the order equal matches are listed. */
object SearchCatalog {
    private const val SPACE_KEY = 49
    private const val WINDOWS_KEY = 256

    fun entries(input: SearchInput, labels: SearchLabels): List<SearchEntry> =
        apps(input, labels) + windows(input, labels) + own(input) + actions(input.windowsHost, labels)

    fun file(path: String, isDirectory: Boolean): SearchEntry = entry(
        "file:$path",
        SearchKind.FILES,
        path.substringAfterLast('/'),
        if (isDirectory) SearchSymbol.FOLDER else SearchSymbol.FILE,
        SearchAction.File(path, isDirectory),
        subtitle = path.substringBeforeLast('/', ""),
    )

    private fun apps(input: SearchInput, labels: SearchLabels): List<SearchEntry> {
        val running = input.running.mapNotNull { app ->
            val bundle = app.bundleIdentifier ?: return@mapNotNull null
            val action = SearchAction.Raise(app.source, bundle)
            entry("app:$bundle", SearchKind.APPS, app.title, SearchSymbol.APP, action, labels.running, app.iconPNGData)
        }
        val listed = running.mapTo(HashSet()) { it.item.id }
        val installed = input.installed.filterNot { "app:${it.bundleIdentifier}" in listed }.map { app ->
            val action = SearchAction.Launch(app.bundleIdentifier)
            entry("app:${app.bundleIdentifier}", SearchKind.APPS, app.title, SearchSymbol.APP, action, iconData = app.iconData)
        }
        return running + installed
    }

    private fun windows(input: SearchInput, labels: SearchLabels): List<SearchEntry> {
        val windows = input.windows.map {
            entry(it.id, SearchKind.WINDOWS, it.title, SearchSymbol.WINDOW, SearchAction.Show(it.source), it.subtitle, it.iconPNGData)
        }
        val displays = input.displays.map {
            entry(it.id, SearchKind.WINDOWS, it.title, SearchSymbol.DISPLAY, SearchAction.Show(it.source))
        }
        val desktops = input.desktops.filter { it.count > 1 }.flatMap { space ->
            (1..space.count).map { index ->
                val action = SearchAction.Desktop(space.displayId, index)
                entry("space:${space.displayId}:$index", SearchKind.WINDOWS, labels.desktop(index), SearchSymbol.DESKTOP, action)
            }
        }
        return windows + displays + desktops
    }

    private fun own(input: SearchInput): List<SearchEntry> {
        val chats = input.chats.map {
            val folder = it.directory.trimEnd('/').substringAfterLast('/')
            entry("chat:${it.id}", SearchKind.PEERING, it.title, SearchSymbol.CHAT, SearchAction.OpenChat(it.id), folder)
        }
        val terminals = input.terminals.map { (id, name) ->
            entry("terminal:$id", SearchKind.PEERING, name, SearchSymbol.TERMINAL, SearchAction.OpenTerminal(id))
        }
        return chats + terminals
    }

    private fun actions(windowsHost: Boolean, labels: SearchLabels): List<SearchEntry> {
        val general = SearchGeneralAction.entries
            .filterNot { windowsHost && it == SearchGeneralAction.MISSION_CONTROL }
            .map {
                val action = if (it == SearchGeneralAction.QUIT) SearchAction.Quit else SearchAction.Press(it.keyCode, it.modifiers)
                entry("action:${it.id}", SearchKind.ACTIONS, labels.actionTitle(it.id), it.symbol, action)
            }
        val press = if (windowsHost) SearchAction.Press(WINDOWS_KEY, 0L) else SearchAction.Press(SPACE_KEY, Modifiers.COMMAND)
        return general +
            entry("action:mac-spotlight", SearchKind.ACTIONS, labels.systemSearch, SearchSymbol.SEARCH, press) +
            entry("action:lock", SearchKind.ACTIONS, labels.lock, SearchSymbol.LOCK, SearchAction.Lock)
    }

    private fun entry(
        id: String,
        kind: SearchKind,
        title: String,
        symbol: SearchSymbol,
        action: SearchAction,
        subtitle: String? = null,
        iconData: String? = null,
    ) = SearchEntry(SearchItem(id, kind, title, subtitle), symbol, action, iconData)
}
