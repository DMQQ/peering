package pl.dmq.peering.session.tour

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TourRunTest {
    private val all = listOf("card", "list")

    @Test
    fun aStepWhoseControlIsNotOnScreenIsDropped() {
        val run = TourRun.start(all, appearing = setOf("list"))

        assertEquals("list", run?.current)
        assertEquals(1, run?.count)
        assertNull(TourRun.start(all, appearing = emptySet()))
    }

    @Test
    fun stepsAreTakenInOrderAndEndAfterTheLast() {
        val first = TourRun.start(all, appearing = all.toSet())!!
        val second = first.next()!!

        assertEquals(1 to "card", first.number to first.current)
        assertEquals(2 to "list", second.number to second.current)
        assertNull(second.next())
    }

    @Test
    fun aControlThatLeavesIsSkippedAndNoneLeftAbandonsTheRun() {
        val run = TourRun.start(all, appearing = all.toSet())!!

        assertEquals("list", run.skippingMissing(setOf("list"))?.current)
        assertNull(run.skippingMissing(emptySet()))
    }
}
