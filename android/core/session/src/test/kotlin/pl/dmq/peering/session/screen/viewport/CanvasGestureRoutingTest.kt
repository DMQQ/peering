package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CanvasGestureRoutingTest {
    @Test
    fun `pan movement made during a pinch is thrown away, so it cannot replay when the pinch ends first`() {
        val during = CanvasGestureRouting.twoFingerPan(ViewSize(74.0, -31.0), whilePinching = true)
        assertTrue(during.resetsRecognizerTranslation)
        assertNull(during.translation)
        assertNull(CanvasGestureRouting.twoFingerPan(ViewSize.ZERO, whilePinching = false).translation)
    }

    @Test
    fun `a pinch release does not apply a stale final scale`() {
        assertNull(CanvasGestureRouting.pinchScale(CanvasGestureRouting.PinchPhase.ENDED, 1.24))
        assertNull(CanvasGestureRouting.pinchScale(CanvasGestureRouting.PinchPhase.CANCELLED, 0.86))
        assertEquals(1.24, CanvasGestureRouting.pinchScale(CanvasGestureRouting.PinchPhase.CHANGED, 1.24)!!, 0.0)
    }

    @Test
    fun `two finger pan suppresses the lift off after a pinch`() {
        assertFalse(CanvasGestureRouting.shouldDeliverTwoFingerPan(whilePinching = false, suppressingAfterPinch = true))
        assertTrue(CanvasGestureRouting.shouldDeliverTwoFingerPan(whilePinching = false, suppressingAfterPinch = false))
    }

    @Test
    fun `pinch translation has one owner`() {
        val moved = ViewSize(18.0, -7.0)
        assertEquals(moved, CanvasGestureRouting.pinchPanTranslation(moved, suppressingAfterPinch = false))
        assertNull(CanvasGestureRouting.pinchPanTranslation(moved, suppressingAfterPinch = true))
    }
}
