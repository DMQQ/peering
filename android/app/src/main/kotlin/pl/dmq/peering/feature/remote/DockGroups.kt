package pl.dmq.peering.feature.remote

import pl.dmq.peering.feature.remote.dock.DockApp

/** What a dock slot can hold. [DockControl.portrait] says which of them the dock shows and in what order. */
enum class DockControl {
    SOURCES, KEYS, CLIPBOARD, SHORTCUTS, TAB,
    LEFT, UP, DOWN, RIGHT, DELETE,
    ESCAPE, SPOTLIGHT, MISSION_CONTROL, MODE, SETTINGS, FILES,
    ;

    companion object {
        /** The first page is the order people learned and does not move. The second holds what a phone reaches for most that is not one tap away: Get file, Esc, Spotlight and Mission Control. */
        val portraitCore = listOf(SOURCES, KEYS, CLIPBOARD, SHORTCUTS, SETTINGS, FILES, ESCAPE, SPOTLIGHT, MISSION_CONTROL, MODE)

        /** Spent only on the holes a wider dock would show on its last page of controls, in pairs that make sense alone. */
        val portraitFillers = listOf(TAB, DELETE, UP, DOWN, LEFT, RIGHT)

        /** Whole pages of controls at any width, so a wide dock does not show one button and holes. The last core control stays last. */
        fun portrait(columns: Int, excluding: Set<DockControl> = emptySet()): List<DockControl> {
            val core = portraitCore - excluding
            val spare = DockPaging.fillers(columns, core.size, portraitFillers.size)
            return core.dropLast(1) + portraitFillers.take(spare) + core.last()
        }
    }
}

/** A run of dock buttons that belong together: either controls or key chords, never both. */
data class DockGroup(
    val id: String,
    val controls: List<DockControl>,
    val actions: List<QuickAction>,
    /** The Mac's apps, drawn before the controls of the same group. */
    val apps: List<DockApp> = emptyList(),
    /** Whether the group keeps a page to itself, so what follows it starts on the next one. */
    val fillsPage: Boolean = false,
) {
    val size: Int get() = apps.size + controls.size + actions.size
}

object DockGroups {
    const val APP_PREFIX = "app-"
    const val APPS_ID = "apps"

    /** What the page of apps already offers, so the controls do not repeat it. */
    private val onAppsPage = setOf(DockControl.SOURCES, DockControl.KEYS)

    /**
     * The Mac's [apps] with the Apps and Keyboard buttons after them on one page, when there are any; then the controls for a
     * dock [columns] wide, then the chords of the application on screen when it has a profile, then the edit chords.
     */
    fun of(profile: ApplicationProfile?, columns: Int, edits: List<QuickAction> = QuickActions.defaults, apps: List<DockApp> = emptyList()): List<DockGroup> {
        val application = profile?.takeIf { it.actions.isNotEmpty() }?.let {
            DockGroup("$APP_PREFIX${it.bundleId}", emptyList(), it.actions.map(::asChord))
        }
        val appsPage = DockGroup(APPS_ID, onAppsPage.toList(), emptyList(), apps, fillsPage = true).takeIf { apps.isNotEmpty() }
        return listOfNotNull(
            appsPage,
            DockGroup("controls", DockControl.portrait(columns, excluding = if (appsPage != null) onAppsPage else emptySet()), emptyList()),
            application,
            DockGroup("edits", emptyList(), edits).takeIf { edits.isNotEmpty() },
        )
    }

    private fun asChord(action: ApplicationAction) =
        QuickAction(action.id, action.title, action.label, action.keyCode, action.modifiers)
}
