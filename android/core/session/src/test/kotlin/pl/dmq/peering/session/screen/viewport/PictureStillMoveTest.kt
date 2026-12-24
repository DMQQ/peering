package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PictureStillMoveTest {
    private val from = PictureViewport()
    private val to = PictureViewport(3.0, ViewSize(-120.0, 40.0))

    @Test
    fun `it starts where it was and ends exactly on the target, then the clock can stop`() {
        val machine = machine()
        machine.moveStill(from, to)
        assertEquals(from, machine.still?.viewport)
        assertTrue(machine.isMoving)
        machine.settle()
        assertEquals(to, machine.still?.viewport)
        assertEquals(true, machine.still?.hasArrived)
        assertFalse(machine.isMoving)
    }

    @Test
    fun `a move to where it already is has arrived at once`() {
        val machine = machine()
        machine.moveStill(to, to)
        assertEquals(true, machine.still?.hasArrived)
        assertFalse(machine.isMoving)
    }

    @Test
    fun `moving the live picture leaves the frozen one on its own path`() {
        val steered = machine()
        val left = machine()
        steered.moveStill(from, to)
        left.moveStill(from, to)
        steered.jumpToFit(PictureViewportMachine.LiftOnReset.NONE)
        steered.pan(ViewSize(30.0, 30.0))
        repeat(6) {
            steered.tick(1.0 / 60)
            left.tick(1.0 / 60)
        }
        assertEquals(left.still?.viewport, steered.still?.viewport)
    }

    @Test
    fun `held elsewhere it stays put, and dropped it is gone`() {
        val machine = machine()
        machine.moveStill(from, to)
        machine.holdStill(from)
        machine.tick(1.0)
        assertEquals(from, machine.still?.viewport)
        machine.dropStill()
        assertNull(machine.still)
        assertFalse(machine.isMoving)
    }

    @Test
    fun `the spring covers no ground at the start and nearly all of it by the end`() {
        assertEquals(0.0, PictureStill.progress(0.0), 0.0)
        assertEquals(1.0, PictureStill.progress(PictureStill.DURATION), 0.02)
    }
}
