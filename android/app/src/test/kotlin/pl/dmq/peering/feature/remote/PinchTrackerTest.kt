package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PinchTrackerTest {
    private fun twoFingers(gap: Double, centreX: Double = 100.0) = listOf(CanvasPoint(centreX - gap, 50.0), CanvasPoint(centreX + gap, 50.0))

    private fun tracker(): PinchTracker = PinchTracker().also { it.rebaseline(twoFingers(40.0)) }

    @Test
    fun fingersThatKeepTheirDistanceAreADragNotAPinch() {
        val tracker = tracker()
        val move = tracker.advance(tracker.frameOf(twoFingers(40.0, centreX = 130.0))!!)

        assertFalse(move.pinching)
        assertEquals(30.0, move.dx, 1e-9)
    }

    @Test
    fun fingersThatSpreadPastTheThresholdPinchWithTheSpreadRatioAsTheZoom() {
        val tracker = tracker()
        val move = tracker.advance(tracker.frameOf(twoFingers(60.0))!!)

        assertTrue(move.pinching)
        assertEquals(1.5, move.zoomFactor, 1e-9)
    }

    @Test
    fun aChangeInTheFingersStartsANewBaselineAndEndsThePinch() {
        val tracker = tracker()
        tracker.advance(tracker.frameOf(twoFingers(60.0))!!)
        tracker.rebaseline(twoFingers(60.0))

        assertFalse(tracker.pinching)
    }
}
