package pl.dmq.peering.feature.remote.dock

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.feature.remote.DockControl
import pl.dmq.peering.feature.remote.DockGroups
import pl.dmq.peering.feature.remote.DockPaging

class DockAppsPagingTest {
    private fun apps(count: Int) = List(count) { DockApp("app.$it", "App $it", null, it == 0) }

    @Test
    fun theAppsLeadTheFirstPageAndAppsAndKeyboardCloseIt() {
        val groups = DockGroups.of(profile = null, columns = 5, apps = apps(3))
        val first = DockPaging.layout(groups, 5).pages.first()

        assertEquals(listOf("app.0", "app.1", "app.2"), first.take(3).map { it.app?.bundleIdentifier })
        assertEquals(listOf(DockControl.SOURCES, DockControl.KEYS), first.drop(3).map { it.control })
    }

    @Test
    fun theControlsDoNotOfferAppsAndKeyboardASecondTime() {
        val groups = DockGroups.of(profile = null, columns = 5, apps = apps(3))
        val controls = groups.single { it.id == "controls" }.controls

        assertFalse(DockControl.SOURCES in controls || DockControl.KEYS in controls)
        assertEquals(DockControl.MODE, controls.last())
    }

    @Test
    fun theControlsPageStillFillsWholeRowsWithoutThoseTwo() {
        for (columns in DockPaging.MIN_PER_PAGE..DockPaging.MAX_PER_PAGE) {
            val controls = DockControl.portrait(columns, excluding = setOf(DockControl.SOURCES, DockControl.KEYS))
            val holes = (columns - controls.size % columns) % columns
            assertTrue("columns $columns left $holes holes", holes < DockControl.portraitFillers.size)
        }
    }

    @Test
    fun aShortRowOfAppsLeavesGapsSoTheControlsStartOnTheNextPage() {
        val laid = DockPaging.layout(DockGroups.of(profile = null, columns = 5, apps = apps(1)), 5)

        assertEquals(5, laid.pages.first().size)
        assertEquals(2, laid.pages.first().count { it.control == null && it.app == null })
        assertEquals(1, laid.firstPageOfGroup["controls"])
    }

    @Test
    fun noAppsMeansTheDockIsAsItWas() {
        val groups = DockGroups.of(profile = null, columns = 5)

        assertEquals(listOf("controls", "edits"), groups.map { it.id })
        assertEquals(DockControl.portrait(5), groups.first().controls)
    }
}
