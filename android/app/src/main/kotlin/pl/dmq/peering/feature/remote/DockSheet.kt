package pl.dmq.peering.feature.remote

import pl.dmq.peering.feature.remote.dock.DockApp
import pl.dmq.peering.session.screen.dock.DockItem
import pl.dmq.peering.session.screen.dock.DockLayout
import pl.dmq.peering.session.screen.dock.DockPaging
import pl.dmq.peering.session.screen.dock.DockStrip

/** One page of the upright dock: the computer's apps with Apps and Keyboard after them, or a page of buttons. */
internal data class DockSheet(val apps: List<DockApp> = emptyList(), val items: List<DockItem<QuickAction>> = emptyList()) {
    companion object {
        fun of(
            appPages: List<List<DockApp>>,
            layout: DockLayout,
            profile: ApplicationProfile?,
            columns: Int,
            oneWindow: Boolean,
            macHost: Boolean,
        ): List<DockSheet> {
            val hidden = DockStrip.hidden(oneWindow, macHost, hasAppsPage = appPages.isNotEmpty())
            val actions = profile?.actions.orEmpty().map { QuickAction(it.id, it.title, it.label, it.keyCode, it.modifiers) }
            val pages = DockPaging.pages(DockStrip.items(layout, hidden, actions), columns)
            return appPages.map { DockSheet(apps = it) } + pages.map { DockSheet(items = it) }
        }
    }
}
