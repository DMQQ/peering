package pl.dmq.peering.ui.kit.computer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.hosts.ComputerFrame

class ComputerLayoutTest {
    private val layouts = ComputerFrame.entries.associateWith { ComputerLayout.of(it, 218f) }

    /** One computer travels from its card to the stage by its screen, so the screen has to lie inside the drawing. */
    @Test
    fun everyScreenLiesInsideItsDrawing() {
        val outside = layouts.filterNot { (_, layout) ->
            layout.focus.left >= 0 && layout.focus.top >= 0 && layout.focus.right <= layout.size.width && layout.focus.bottom <= layout.size.height
        }
        assertEquals(emptyMap<ComputerFrame, ComputerLayout>(), outside)
    }

    /** Cards line up, whatever computer each one shows. */
    @Test
    fun everyComputerIsAboutAsLargeAsTheMacBook() {
        val macBook = layouts.getValue(ComputerFrame.MacBook).size
        for ((frame, layout) in layouts) {
            assertEquals("$frame width", macBook.width, layout.size.width, macBook.width * 0.02f)
            assertEquals("$frame height", macBook.height, layout.size.height, macBook.height * 0.06f)
        }
    }

    @Test
    fun aDrawingGrowsWithTheDisplayWidthItIsGiven() {
        val large = ComputerLayout.of(ComputerFrame.WindowsPc, 436f)
        assertEquals(480f, large.size.width, 0.01f)
        assertEquals(62.4f, large.focus.top, 0.01f)
        assertTrue(large.focus.width > large.focus.height)
    }
}
