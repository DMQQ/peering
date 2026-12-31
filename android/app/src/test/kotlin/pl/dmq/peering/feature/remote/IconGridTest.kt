package pl.dmq.peering.feature.remote

import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class IconGridTest {
    /** What the panel leaves the list: 16 dp of inset on each side of a panel 8 dp in from each edge of the screen. */
    private fun columns(screen: Int) = IconGrid.fitting((screen - 48).dp).columns

    @Test
    fun `six apps fit across most phones, five across a narrow one and more across a tablet`() {
        assertEquals(6, columns(412))
        assertEquals(6, columns(393))
        assertEquals(5, columns(360))
        assertTrue(columns(700) > 8)
    }

    @Test
    fun `a row of icons never comes out wider than the list`() {
        for (width in 100..900) {
            val grid = IconGrid.fitting(width.dp)
            assertTrue("$width", grid.iconSize * grid.columns + IconGrid.GAP * (grid.columns - 1) <= width.dp)
        }
    }
}
