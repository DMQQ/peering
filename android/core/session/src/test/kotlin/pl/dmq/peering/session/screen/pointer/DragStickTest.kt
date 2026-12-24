package pl.dmq.peering.session.screen.pointer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DragStickTest {
    private val origin = ScreenPoint(100.0, 100.0)

    @Test
    fun `the knob follows the finger inside the rim`() {
        val stick = DragStick.at(origin, ScreenPoint(110.0, 90.0), 40.0)

        assertEquals(ScreenSize(10.0, -10.0), stick.knob)
        assertTrue(stick.isHeld)
    }

    @Test
    fun `the knob stops at the rim in the finger's direction`() {
        val stick = DragStick.at(origin, ScreenPoint(400.0, 500.0), 50.0)

        assertEquals(ScreenSize(30.0, 40.0), stick.knob)
    }

    @Test
    fun `a lifted finger leaves the knob centred`() {
        val stick = DragStick.at(origin, null, 40.0)

        assertEquals(ScreenSize.ZERO, stick.knob)
        assertFalse(stick.isHeld)
    }
}
