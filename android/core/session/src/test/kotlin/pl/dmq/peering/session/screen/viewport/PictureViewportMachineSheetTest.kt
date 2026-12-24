package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PictureViewportMachineSheetTest {
    private fun underSheet() = machine().apply {
        update(scene(cover = 480.0))
        settle()
    }

    @Test
    fun `a fitted picture under a sheet rests on it with the gap, and in the middle with none`() {
        val machine = underSheet()
        assertEquals(472.0, machine.bottomEdge(), 0.01)
        machine.update(scene())
        machine.settle()
        assertEquals(ViewSize.ZERO, machine.drawn.pan)
    }

    @Test
    fun `a second sheet opening finds the same rest, whatever the picture did in between`() {
        val machine = underSheet()
        val first = machine.drawn
        machine.update(scene())
        machine.settle()
        machine.pan(ViewSize(12.0, -30.0))
        machine.jumpToFit(PictureViewportMachine.LiftOnReset.AT_ONCE)
        machine.update(scene())
        machine.update(scene(cover = 480.0))
        machine.settle()
        assertEquals(first, machine.drawn)
    }

    @Test
    fun `a pinch that fits the picture again with a sheet open leaves it above the sheet`() {
        val machine = underSheet()
        machine.pinchAndRelease(1.5)
        machine.pinchAndRelease(0.5)
        assertTrue(machine.user.zoom <= 1.01)
        assertTrue(machine.bottomEdge() <= 480)
        assertTrue(machine.drawn.pan.height < 0)
    }

    @Test
    fun `a picture pinched in a little keeps its bottom edge off the sheet, and gives the lift back`() {
        val machine = underSheet()
        machine.pinchAndRelease(1.2)
        assertTrue(machine.bottomEdge() <= 480.01)
        val zoom = machine.user.zoom
        machine.update(scene())
        machine.settle()
        assertEquals(zoom, machine.drawn.zoom, 0.0)
        assertEquals(machine.user.pan.height, machine.drawn.pan.height, 0.01)
        assertEquals(0.0, machine.lift, 0.0)
    }

    @Test
    fun `dragging a zoomed picture under a sheet moves it by exactly the finger's travel`() {
        val machine = machine()
        machine.update(scene(cover = 480.0))
        machine.pinchAndRelease(3.0)
        val before = machine.drawn.pan
        machine.pan(ViewSize(-20.0, -35.0))
        assertEquals(before.width - 20, machine.drawn.pan.width, 1e-9)
        assertEquals(before.height - 35, machine.drawn.pan.height, 1e-9)
    }

    @Test
    fun `the bottom edge can be brought up to a sheet and no further than the sheet's top`() {
        val machine = machine()
        machine.update(scene(cover = 480.0))
        machine.pinch(3.0, ViewPoint(200.0, 400.0))
        machine.endPinch()
        repeat(20) { machine.pan(ViewSize(0.0, -500.0)) }
        machine.settle()
        assertTrue(machine.bottomEdge() <= 480.01)
    }

    @Test
    fun `a sheet that changes while a reset runs bends the move, no frame jumps`() {
        val machine = underSheet()
        machine.pinchAndRelease(2.0, 100.0, 300.0)
        machine.reset()
        repeat(6) { machine.tick(1.0 / 60) }
        machine.update(scene(cover = 420.0))
        assertTrue(machine.settle() < 25)
        assertEquals(PictureViewport(), machine.user)
        assertEquals(412.0, machine.bottomEdge(), 0.01)
    }

    @Test
    fun `switching from one sheet to a taller one glides without a drop to the middle`() {
        val machine = underSheet()
        machine.update(scene(cover = 300.0))
        val start = machine.drawn.pan.height
        var lowest = start
        repeat(120) {
            machine.tick(1.0 / 60)
            lowest = maxOf(lowest, machine.drawn.pan.height)
        }
        assertTrue(lowest <= start + 0.01)
        assertTrue(machine.drawn.pan.height < -40)
    }

    @Test
    fun `the spot under the fingers stays there while a sheet is open, during the pinch and after it`() {
        val machine = machine(cover = 480.0)
        machine.settle()
        val middle = machine.scene.canvas.height / 2
        val anchor = ViewPoint(200.0, middle + machine.drawn.pan.height - 15)
        val held = (anchor.y - middle - machine.drawn.pan.height) / machine.drawn.zoom
        fun drawnSpot() = middle + held * machine.drawn.zoom + machine.drawn.pan.height
        repeat(30) {
            machine.pinch(1.04, anchor)
            machine.tick(1.0 / 60)
            assertEquals(anchor.y, drawnSpot(), 0.5)
        }
        machine.endPinch()
        machine.settle()
        assertEquals(anchor.y, drawnSpot(), 0.5)
    }

    @Test
    fun `a pinch ends while the sheet is still sliding up and the picture still arrives above it`() {
        val machine = machine()
        machine.update(scene(cover = 700.0))
        repeat(4) { machine.tick(1.0 / 60) }
        machine.pinch(0.9, ViewPoint(200.0, 400.0))
        machine.update(scene(cover = 480.0))
        machine.endPinch()
        machine.settle()
        assertTrue(machine.bottomEdge() <= 480.01)
    }

    @Test
    fun `the keyboard bar centres a fitted picture in the room above it`() {
        val machine = machine()
        machine.update(scene(cover = 500.0, gap = null))
        machine.settle()
        val top = (800 - 225) / 2.0 + machine.drawn.pan.height
        assertEquals(60 + (500 - 60 - 225) / 2.0, top, 0.01)
    }

    @Test
    fun `a picture zoomed over a sheet stays where it is when the sheet closes`() {
        val machine = machine(cover = 480.0)
        machine.settle()
        machine.pinchAndRelease(2.0, 200.0, 250.0)
        val seen = machine.drawn
        machine.update(scene())
        machine.settle()
        assertEquals(seen.pan.height, machine.drawn.pan.height, 0.5)
        assertEquals(seen.zoom, machine.drawn.zoom, 0.0)
    }
}
