package pl.dmq.peering.session.screen.pointer

import org.junit.Assert.assertEquals
import org.junit.Test

class PointerTravelTest {
    @Test
    fun `a laptop display already in points is left alone`() {
        val size = ScreenSize(1512.0, 982.0)

        assertEquals(size, PointerTravel.pointSize(size))
    }

    @Test
    fun `a large panel reported in pixels is halved`() {
        assertEquals(ScreenSize(2560.0, 1440.0), PointerTravel.pointSize(ScreenSize(5120.0, 2880.0)))
    }
}
