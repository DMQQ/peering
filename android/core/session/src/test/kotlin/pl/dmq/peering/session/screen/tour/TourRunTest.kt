package pl.dmq.peering.session.screen.tour

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TourRunTest {
    @Test
    fun `a run holds only the steps on screen, in the tour's order`() {
        val run = TourRun.start(setOf(TourTarget.DOCK, TourTarget.PICTURE))!!

        assertEquals(TourTarget.PICTURE, run.current)
        assertEquals(2, run.count)
        assertEquals(TourTarget.DOCK, run.advanced().current)
        assertTrue(run.advanced().advanced().isFinished)
    }

    @Test
    fun `nothing on screen starts no run`() {
        assertNull(TourRun.start(emptySet()))
    }
}
