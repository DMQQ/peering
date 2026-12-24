package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ScrollWheelTest {

    @Test
    fun travelBecomesWholeNotchesAndTheRemainderCarries() {
        val wheel = ScrollWheelState()

        assertEquals(0, wheel.roll(11.0))
        assertEquals(1, wheel.roll(2.0))
        assertEquals(-2, wheel.roll(-25.0))
    }

    @Test
    fun aFastFlickDeliversEveryNotchItCrossed() {
        assertEquals(3, ScrollWheelState().roll(37.0))
    }

    @Test
    fun seatingMovesAtMostHalfANotchToTheNearestDetent() {
        val wheel = ScrollWheelState()
        wheel.roll(7.0)

        assertEquals(1, wheel.seat())
        assertEquals(0, wheel.seat())
        assertEquals(1, wheel.delivered)
    }

    @Test
    fun aFlickIsCappedAndASlowDragDoesNotCoast() {
        assertEquals(WheelSpin.LAUNCH_LIMIT, WheelSpin.launch(pointsPerSecond = 1_000_000.0), 0.0)
        assertEquals(0.0, WheelSpin.duration(WheelSpin.STALLING), 0.0)
        assertTrue(WheelSpin.duration(60.0) > 0)
    }
}
