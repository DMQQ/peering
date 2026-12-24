package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PictureViewportMachineFollowTest {
    @Test
    fun `closing the keyboard keeps the zoom the caret follow reached`() {
        val machine = machine()
        machine.update(scene(cover = 480.0))
        machine.settle()
        machine.follow(PictureViewport(2.0, ViewSize(40.0, -90.0)))
        machine.settle()
        assertTrue(machine.isFollowingCaret)
        machine.endCaretFollow()
        machine.settle()
        assertEquals(2.0, machine.user.zoom, 0.0)
        assertFalse(machine.isFollowingCaret)
    }

    @Test
    fun `a picture the user moved stays where it is, and is not followed again until resumed`() {
        val machine = machine()
        machine.follow(PictureViewport(2.0, ViewSize(0.0, -90.0)))
        machine.settle()
        machine.pan(ViewSize(15.0, 0.0))
        assertTrue(machine.caretIsReleased)
        machine.follow(PictureViewport(3.0))
        assertNull(machine.caretGoal)
        val held = machine.user
        machine.endCaretFollow()
        machine.settle()
        assertEquals(held, machine.user)
        machine.follow(PictureViewport(2.0))
        machine.resumeCaretFollow()
        machine.follow(PictureViewport(2.0))
        assertNotNull(machine.caretGoal)
    }

    @Test
    fun `a new caret target mid glide keeps the speed already gathered`() {
        val machine = machine()
        machine.follow(PictureViewport(2.0, ViewSize(0.0, -200.0)))
        repeat(10) { machine.tick(1.0 / 60) }
        val before = machine.drawn.pan.height
        machine.follow(PictureViewport(2.0, ViewSize(0.0, -260.0)))
        machine.tick(1.0 / 60)
        assertTrue(machine.drawn.pan.height - before < -0.2)
    }
}
