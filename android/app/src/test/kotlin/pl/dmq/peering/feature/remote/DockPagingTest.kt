package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DockPagingTest {
    private fun chords(count: Int) = List(count) { QuickAction("c$it", "k$it", "l$it", it, 0L) }

    private fun groups(app: Int = 0, edits: Int = 2): List<DockGroup> {
        val base = DockGroups.of(profile = null, columns = 5, edits = chords(edits))
        return if (app == 0) base else listOf(base[0], DockGroup("app-x", emptyList(), chords(app))) + base.drop(1)
    }

    @Test
    fun controlsFillPagesInOrderWithTheRemainderOnTheLast() {
        val pages = DockPaging.layout(groups(edits = 3), 5).pages
        assertEquals(listOf(5, 5, 3), pages.map { it.size })
        assertEquals(DockControl.SOURCES, pages[0][0].control)
        assertEquals(DockControl.MODE, pages[1][4].control)
    }

    @Test
    fun aGroupBeginningMidPageContinuesOnThatPage() {
        val controls = DockGroup("controls", DockControl.portraitCore.take(8), emptyList())
        val laid = DockPaging.layout(listOf(controls, DockGroup("app-x", emptyList(), chords(4))), 5)
        assertEquals(1, laid.firstPageOfGroup["app-x"])
        assertEquals(1, laid.pageOfApplication())
        assertEquals(3, laid.pages[1].count { it.control != null })
        assertEquals(2, laid.pages[1].count { it.action != null })
    }

    @Test
    fun aGroupStartingOnAFullPageGoesToTheNext() {
        val full = DockGroup("controls", DockControl.portraitCore.take(5), emptyList())
        val laid = DockPaging.layout(listOf(full, DockGroup("app-x", emptyList(), chords(3))), 5)
        assertEquals(2, laid.pages.size)
        assertEquals(1, laid.pageOfApplication())
    }

    @Test
    fun noApplicationMeansNoApplicationPage() {
        assertNull(DockPaging.layout(groups(), 5).pageOfApplication())
    }

    @Test
    fun onlyTheFirstSlotOfEachGroupStartsIt() {
        val slots = DockPaging.layout(groups(app = 3), 4).pages.flatten()
        assertEquals(3, slots.count { it.startsGroup })
        assertTrue(slots.first().startsGroup)
    }

    @Test
    fun sparesCloseTheGapALastPageWouldShowAsFarAsTheyReach() {
        assertEquals(0, DockPaging.fillers(5, 10, 6))
        assertEquals(2, DockPaging.fillers(6, 10, 6))
        assertEquals(4, DockPaging.fillers(7, 10, 6))
        assertEquals(6, DockPaging.fillers(8, 10, 6))
        assertEquals(6, DockPaging.fillers(9, 10, 6))
        assertEquals(0, DockPaging.fillers(10, 10, 6))
        assertEquals(0, DockPaging.fillers(0, 10, 6))
    }

    @Test
    fun perPageFitsTheWidthAndStaysInRange() {
        assertEquals(5, DockPaging.perPage(400f, 64f))
        assertEquals(4, DockPaging.perPage(278f, 64f))
        assertEquals(3, DockPaging.perPage(120f, 64f))
    }

    @Test
    fun atFourPerPageEveryPageButTheLastIsFullAndNoSlotIsLost() {
        val laid = DockPaging.layout(groups(app = 3, edits = 5), 4)
        val slots = laid.pages.flatten()

        assertTrue(laid.pages.dropLast(1).all { it.size == 4 })
        assertTrue(laid.pages.last().size in 1..4)
        assertEquals(slots.size, groups(app = 3, edits = 5).sumOf { it.controls.size + it.actions.size })
    }

    @Test
    fun aPhoneDockKeepsItsFiveColumns() {
        assertEquals(5, DockPaging.columns(302f, 52f))
        assertEquals(5, DockPaging.columns(277f, 52f))
        assertEquals(5, DockPaging.columns(359f, 52f))
    }

    @Test
    fun aWideDockGainsAColumnForEveryCellWidthItHas() {
        assertEquals(9, DockPaging.columns(542f, 52f))
        assertEquals(10, DockPaging.columns(606f, 52f))
    }

    @Test
    fun aNarrowDockStillFallsBackToFewerColumns() {
        assertEquals(4, DockPaging.columns(220f, 52f))
        assertEquals(3, DockPaging.columns(120f, 52f))
    }
}
