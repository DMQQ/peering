package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.Modifiers

class DockGroupsTest {
    @Test
    fun theControlsComeFirstInOneGroupThenTheEditChords() {
        val groups = DockGroups.of(profile = null, columns = COLUMNS)

        assertEquals(listOf("controls", "edits"), groups.map { it.id })
        assertEquals(DockControl.portrait(COLUMNS), groups.first().controls)
        assertEquals(QuickActions.defaults, groups.last().actions)
    }

    @Test
    fun theApplicationOnScreenGetsItsOwnGroupAfterTheControls() {
        val vscode = ApplicationProfiles.forBundle("com.microsoft.VSCode")

        val groups = DockGroups.of(profile = vscode, columns = COLUMNS)

        assertEquals(listOf("controls", "app-com.microsoft.VSCode", "edits"), groups.map { it.id })
        assertEquals("⌘⇧P", groups[1].actions.first().chord)
    }

    @Test
    fun groupBoundariesFallWhereTheItemKindsChange() {
        val vscode = ApplicationProfiles.forBundle("com.microsoft.VSCode")

        val groups = DockGroups.of(profile = vscode, columns = COLUMNS)

        assertEquals(DockControl.portrait(COLUMNS).size, groups[0].size)
        assertTrue(groups.drop(1).all { it.controls.isEmpty() && it.actions.isNotEmpty() })
        assertEquals(DockControl.portrait(COLUMNS).size + groups[1].size + groups[2].size, groups.sumOf { it.size })
    }

    @Test
    fun noEditsLeavesNoEmptyGroup() {
        assertEquals(listOf("controls"), DockGroups.of(profile = null, columns = COLUMNS, edits = emptyList()).map { it.id })
    }

    @Test
    fun quitAsksBeforeItIsSent() {
        val quit = QuickActions.defaults.single { it.id == "quit" }

        assertTrue(quit.confirms)
        assertEquals(Modifiers.COMMAND, quit.modifiers)
        assertEquals(12, quit.keyCode)
    }

    @Test
    fun anUnknownApplicationHasNoProfile() {
        assertEquals(null, ApplicationProfiles.forBundle("com.example.unknown"))
        assertEquals(null, ApplicationProfiles.forBundle(null))
    }

    @Test
    fun theControlsPageInWholeRowsAtEveryWidth() {
        for (columns in DockPaging.MIN_PER_PAGE..DockPaging.MAX_PER_PAGE) {
            val controls = DockControl.portrait(columns)
            val spare = DockControl.portraitFillers.size
            val holes = (columns - controls.size % columns) % columns
            assertTrue("columns $columns left $holes holes", holes == 0 || controls.size - DockControl.portraitCore.size == spare)
        }
    }

    @Test
    fun theFirstControlsAreTheOrderPeopleLearnedAndModeStaysLast() {
        val controls = DockControl.portrait(COLUMNS)
        assertEquals(DockControl.portraitCore.take(4), controls.take(4))
        assertEquals(DockControl.MODE, controls.last())
    }

    @Test
    fun escapeSpotlightAndMissionControlAreOnTheSecondPageAtFiveColumns() {
        val second = DockControl.portrait(5).drop(5)
        assertTrue(DockControl.ESCAPE in second && DockControl.SPOTLIGHT in second && DockControl.MISSION_CONTROL in second)
    }

    private companion object {
        const val COLUMNS = 5
    }
}
