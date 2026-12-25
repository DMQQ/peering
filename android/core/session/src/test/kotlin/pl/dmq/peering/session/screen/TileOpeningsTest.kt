package pl.dmq.peering.session.screen

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TileOpeningsTest {
    private val tiles = setOf("window:1", "window:2")

    @Test
    fun aTileThatShowedNothingIsNotTriedAgain() {
        val openings = TileOpenings()
        assertTrue(openings.mayOpen(tiles, "window:1"))

        assertTrue(openings.gaveNothing("window:1", shownSourceId = "mosaic"))

        assertFalse(openings.mayOpen(tiles, "window:1"))
        assertTrue(openings.mayOpen(tiles, "window:2"))
    }

    @Test
    fun aTileWithItsPictureStays() {
        val openings = TileOpenings()
        openings.mayOpen(tiles, "window:1")

        assertFalse(openings.gaveNothing("window:1", shownSourceId = "window:1"))
        assertTrue(openings.mayOpen(tiles, "window:1"))
    }

    @Test
    fun anotherArrangementStartsAfresh() {
        val openings = TileOpenings()
        openings.mayOpen(tiles, "window:1")
        openings.gaveNothing("window:1", shownSourceId = null)

        assertTrue(openings.mayOpen(tiles + "window:3", "window:1"))
    }
}
