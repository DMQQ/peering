package pl.dmq.peering.feature.remote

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
        fun portrait(columns: Int): List<DockControl> {
            val spare = DockPaging.fillers(columns, portraitCore.size, portraitFillers.size)
            return portraitCore.dropLast(1) + portraitFillers.take(spare) + portraitCore.last()
        }
    }
}

/** A run of dock buttons that belong together: either controls or key chords, never both. */
data class DockGroup(val id: String, val controls: List<DockControl>, val actions: List<QuickAction>) {
    val size: Int get() = controls.size + actions.size
}

object DockGroups {
    const val APP_PREFIX = "app-"

    /** The controls for a dock [columns] wide, then the chords of the application on screen when it has a profile, then the edit chords. */
    fun of(profile: ApplicationProfile?, columns: Int, edits: List<QuickAction> = QuickActions.defaults): List<DockGroup> {
        val application = profile?.takeIf { it.actions.isNotEmpty() }?.let {
            DockGroup("$APP_PREFIX${it.bundleId}", emptyList(), it.actions.map(::asChord))
        }
        return listOfNotNull(
            DockGroup("controls", DockControl.portrait(columns), emptyList()),
            application,
            DockGroup("edits", emptyList(), edits).takeIf { edits.isNotEmpty() },
        )
    }

    private fun asChord(action: ApplicationAction) =
        QuickAction(action.id, action.title, action.label, action.keyCode, action.modifiers)
}
