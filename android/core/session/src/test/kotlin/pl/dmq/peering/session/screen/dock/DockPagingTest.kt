package pl.dmq.peering.session.screen.dock

import org.junit.Assert.assertEquals
import org.junit.Test

class DockPagingTest {
    @Test
    fun `pages are evenly filled and keep their order`() {
        val expected = listOf((1..6).toList(), (7..11).toList(), (12..16).toList())
        assertEquals(expected, DockPaging.pages((1..16).toList(), 6))
    }

    @Test
    fun `one control past a full page is not left alone on the next`() {
        assertEquals(listOf(4, 3), DockPaging.pages((1..7).toList(), 6).map { it.size })
    }

    @Test
    fun `nothing to show, or no room, is no pages`() {
        assertEquals(emptyList<List<Int>>(), DockPaging.pages(emptyList<Int>(), 6))
        assertEquals(emptyList<List<Int>>(), DockPaging.pages(listOf(1), 0))
    }
}
