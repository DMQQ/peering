package pl.dmq.peering.session.screen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ZoomPillRulesTest {
    private fun shown(
        zoom: Double = 2.0,
        mosaic: Boolean = false,
        panelInTheWay: Boolean = false,
        pillExpanded: Boolean = false,
        holdDragging: Boolean = false,
    ) = ZoomPillRules.shown(zoom, mosaic, panelInTheWay, pillExpanded, holdDragging)

    @Test
    fun itShowsOnlyOnceThePictureIsZoomedPastAHair() {
        assertTrue(shown(zoom = 1.02))
        assertFalse(shown(zoom = 1.01))
        assertFalse(shown(zoom = 0.8))
    }

    @Test
    fun anythingElseHoldingTheScreenTakesItAway() {
        assertFalse(shown(mosaic = true))
        assertFalse(shown(panelInTheWay = true))
        assertFalse(shown(pillExpanded = true))
        assertFalse(shown(holdDragging = true))
    }

    @Test
    fun itStandsUnderTheStatusBarOrElseTheSafeAreaAndAboveTheKeyboardBar() {
        assertEquals(108.0, ZoomPillRules.top(statusBottom = 100.0, safeTop = 30.0, keyboardBarTop = null), 0.0)
        assertEquals(38.0, ZoomPillRules.top(statusBottom = null, safeTop = 30.0, keyboardBarTop = null), 0.0)
        assertEquals(448.0, ZoomPillRules.top(statusBottom = 100.0, safeTop = 30.0, keyboardBarTop = 500.0), 0.0)
    }
}
