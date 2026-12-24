package pl.dmq.peering.session.recovery

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ConnectProgressTest {
    private fun at(stage: Int, seconds: Double) = ConnectProgress.fraction(stage, seconds)

    @Test
    fun onlyTheLastStepReachesFull() {
        assertEquals(1.0, at(3, 0.0), 0.0)
        (0..2).forEach { assertTrue(at(it, 10_000.0) < 1.0) }
    }

    @Test
    fun aPendingStepNeverReachesTheNextFloor() {
        (0..2).forEach { assertTrue(at(it, 10_000.0) < at(it + 1, 0.0)) }
    }

    @Test
    fun timeOnlyMovesTheFigureForward() {
        val figures = (0..24).map { at(1, it * 0.25) }
        assertEquals(figures.sorted(), figures)
        assertTrue(figures.last() > figures.first())
    }

    @Test
    fun aStageOutsideTheRangeIsClamped() {
        assertEquals(at(0, 0.0), at(-2, 0.0), 0.0)
        assertEquals(1.0, at(9, 0.0), 0.0)
    }
}
