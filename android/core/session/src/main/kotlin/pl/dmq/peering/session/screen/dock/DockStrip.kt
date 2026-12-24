package pl.dmq.peering.session.screen.dock

import kotlin.math.floor

/** One button of the upright dock. [A] is what the screen knows an application's own shortcut as. */
sealed interface DockItem<out A> {
    data class Button(val button: DockButton) : DockItem<Nothing>

    data class Custom(val shortcut: DockLayout.Shortcut) : DockItem<Nothing>

    data class AppAction<A>(val action: A) : DockItem<A>
}

/** What the upright dock holds, in what order, and how many cells a page of it has. */
object DockStrip {
    private const val CELL = 60.0
    private const val WIDTH_FRACTION = 0.96
    private const val SIDE_PADDING = 4.0
    private const val MIN_COLUMNS = 5
    private const val APPS_PAGE_COLUMNS = 6
    private const val APPS_AND_KEYBOARD = 2

    /** The tools the dock leads with; an application's shortcuts follow whichever of them are shown. */
    private val tools = listOf(DockButton.SOURCES, DockButton.KEYS, DockButton.TRACKPAD, DockButton.CLIPBOARD, DockButton.FILES, DockButton.SHORTCUTS)
        .map { it.id }.toSet()

    fun columns(screenWidth: Double): Int {
        val fit = floor((screenWidth * WIDTH_FRACTION - 2 * SIDE_PADDING) / CELL).toInt()
        return fit.coerceAtMost(DockButton.entries.size).coerceAtLeast(MIN_COLUMNS)
    }

    /** How many apps share a page with the Apps and Keyboard buttons. */
    fun appsPerPage(columns: Int): Int = columns.coerceAtLeast(APPS_PAGE_COLUMNS) - APPS_AND_KEYBOARD

    /**
     * Mission Control draws on the computer's own screen, which a picture of one window or app does not include, and only a
     * Mac has it. A page of apps already ends in Apps and Keyboard.
     */
    fun hidden(oneWindow: Boolean, macHost: Boolean, hasAppsPage: Boolean): Set<DockButton> = buildSet {
        if (oneWindow || !macHost) add(DockButton.MISSION_CONTROL)
        if (hasAppsPage) {
            add(DockButton.SOURCES)
            add(DockButton.KEYS)
        }
    }

    fun <A> items(layout: DockLayout, hidden: Set<DockButton>, appActions: List<A>): List<DockItem<A>> {
        val shown = layout.arranged(DockButton.ids).filterNot { id -> hidden.any { it.id == id } }
        val items: MutableList<DockItem<A>> = shown.mapNotNull { id ->
            DockButton.fromId(id)?.let { DockItem.Button(it) } ?: layout.shortcut(id)?.let { DockItem.Custom(it) }
        }.toMutableList()
        if (layout.showsAppActions) {
            val at = DockButton.ids.count { id -> id in tools && hidden.none { it.id == id } }
            items.addAll(at.coerceAtMost(items.size), appActions.map { DockItem.AppAction(it) })
        }
        return items
    }
}
