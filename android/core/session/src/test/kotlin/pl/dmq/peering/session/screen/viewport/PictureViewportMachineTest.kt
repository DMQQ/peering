package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class PictureViewportMachineTest {
    @Test
    fun `a new pinch takes a running reset from it`() {
        val machine = machine()
        machine.pinchAndRelease(2.0)
        machine.reset()
        machine.tick(1.0 / 60)
        val zoom = machine.user.zoom
        machine.pinch(1.1, ViewPoint(200.0, 400.0))
        machine.tick(0.5)
        assertEquals(zoom * 1.1, machine.user.zoom, 0.001)
    }

    @Test
    fun `a pinch does not clamp the pan under the fingers, and the end of it brings the picture inside`() {
        val machine = machine()
        machine.pinch(2.0, ViewPoint(380.0, 100.0))
        machine.pan(ViewSize(-900.0, 0.0))
        assertTrue(abs(machine.user.pan.width) > machine.scene.panLimit(machine.user.zoom).width)
        machine.endPinch()
        machine.settle()
        assertTrue(abs(machine.user.pan.width) <= machine.scene.panLimit(machine.user.zoom).width + 0.01)
    }

    @Test
    fun `zoomed out to fit with no cover, the pan is back at the middle`() {
        val machine = machine()
        machine.pinchAndRelease(2.0, 300.0, 300.0)
        machine.pinchAndRelease(0.4, 300.0, 300.0)
        assertTrue(machine.user.zoom < 1.01)
        assertTrue(abs(machine.user.pan.width) <= 80)
    }

    @Test
    fun `a turn of the phone brings a pan from the other orientation inside the new range`() {
        val machine = machine()
        machine.pinchAndRelease(3.0)
        machine.pan(ViewSize(300.0, 0.0))
        machine.update(scene(canvas = ViewSize(800.0, 400.0)))
        machine.settle()
        assertTrue(abs(machine.user.pan.width) <= machine.scene.panLimit(machine.user.zoom).width + 0.01)
    }

    @Test
    fun `a hard reset to the fit can arrive already lifted, or uncovered and then rise`() {
        val machine = machine()
        machine.update(scene(cover = 480.0))
        machine.settle()
        machine.pinchAndRelease(2.0)
        machine.jumpToFit(PictureViewportMachine.LiftOnReset.AT_ONCE)
        assertEquals(machine.fittedRest, machine.drawn)
        assertFalse(machine.isMoving)
        machine.jumpToFit(PictureViewportMachine.LiftOnReset.NONE)
        assertEquals(ViewSize.ZERO, machine.drawn.pan)
        assertTrue(machine.isMoving)
        machine.settle()
        assertEquals(machine.fittedRest, machine.drawn)
    }

    @Test
    fun `nothing moves when nothing changed`() {
        val machine = machine()
        assertFalse(machine.isMoving)
        assertFalse(machine.tick(1.0 / 60))
        machine.update(scene(cover = 480.0))
        assertTrue(machine.isMoving)
        machine.settle()
        assertFalse(machine.isMoving)
    }

    @Test
    fun `the follow comes to rest exactly on its target`() {
        val machine = PictureViewportMachine(
            ViewportScene(ViewSize(393.0, 852.0), ViewSize(3024.0, 1964.0), topInset = 59.0),
        )
        val target = PictureViewport(2.9, ViewSize(-140.0, 30.0))
        machine.follow(target)
        machine.settle(1200)
        assertEquals(target, machine.drawn)
    }

    @Test
    fun `a window that turns tall on the computer comes back to the middle`() {
        val wide = ViewportScene(ViewSize(800.0, 400.0), ViewSize(1600.0, 900.0))
        val machine = PictureViewportMachine(wide)
        machine.pinchAndRelease(2.0, 100.0, 200.0)
        assertTrue(machine.drawn.pan.width > 0)
        machine.update(wide.copy(pixelSize = ViewSize(900.0, 1600.0)))
        machine.settle()
        assertEquals(0.0, machine.drawn.pan.width, 0.0)
    }
}
