package pl.dmq.peering.session.screen.pointer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StickZoneTest {
    private val canvas = ScreenSize(800.0, 400.0)

    @Test
    fun `a drag from either lower corner brings it up`() {
        assertTrue(StickZone.allows(ScreenPoint(100.0, 300.0), canvas))
        assertTrue(StickZone.allows(ScreenPoint(700.0, 300.0), canvas))
    }

    @Test
    fun `the middle and the top of the screen never do`() {
        assertFalse(StickZone.allows(ScreenPoint(400.0, 300.0), canvas))
        assertFalse(StickZone.allows(ScreenPoint(100.0, 80.0), canvas))
        assertFalse(StickZone.allows(ScreenPoint(700.0, 80.0), canvas))
    }

    @Test
    fun `the click buttons sit across from the stick and stay on screen`() {
        val size = ScreenSize(132.0, 106.0)

        assertEquals(ScreenPoint(100.0, 300.0), StickZone.clickButtons(ScreenPoint(700.0, 300.0), canvas, size))
        assertEquals(ScreenPoint(734.0, 347.0), StickZone.clickButtons(ScreenPoint(10.0, 390.0), canvas, size))
    }

    @Test
    fun `only a tap on the stick itself is a tap on it`() {
        val origin = ScreenPoint(700.0, 300.0)

        assertTrue(StickZone.hits(ScreenPoint(730.0, 320.0), origin, 104.0))
        assertFalse(StickZone.hits(ScreenPoint(640.0, 300.0), origin, 104.0))
    }
}
