package pl.dmq.peering.session.screen.pointer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.wire.MouseButton
import pl.dmq.peering.wire.MouseDown
import pl.dmq.peering.wire.MouseMove
import pl.dmq.peering.wire.MouseUp
import pl.dmq.peering.wire.RemoteCommand
import pl.dmq.peering.wire.Scroll

class TrackpadPadTest {
    private val sent = mutableListOf<RemoteCommand>()
    private val driver = PointerDriver({ sent += it }, { ScreenSize(1000.0, 1000.0) }, { 1.0 })
    private val pad = TrackpadPad(driver) {}.also { it.size = ScreenSize(200.0, 200.0) }

    @Test
    fun aHoldAndAMoveDragsWithTheButtonDown() {
        pad.touch.down(1, ViewPoint(10.0, 10.0), 0)
        pad.touch.holdElapsed(300)
        pad.touch.move(1, ViewPoint(30.0, 10.0))
        pad.touch.up(1, ViewPoint(30.0, 10.0), 600)
        assertEquals(MouseDown(MouseButton.LEFT), sent[1])
        assertTrue(sent[2] is MouseMove)
        assertEquals(MouseUp(MouseButton.LEFT), sent.last())
    }

    @Test
    fun withoutAPictureSpreadingFingersStillScroll() {
        pad.touch.down(1, ViewPoint(50.0, 100.0), 0)
        pad.touch.down(2, ViewPoint(150.0, 100.0), 5)
        pad.touch.move(mapOf(1 to ViewPoint(30.0, 140.0), 2 to ViewPoint(170.0, 140.0)))
        assertEquals(listOf<RemoteCommand>(Scroll(0.0, 80.0)), sent)
    }
}
