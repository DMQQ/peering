package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.feature.sessionmode.TrackpadSwipe
import pl.dmq.peering.session.screen.pointer.PointerDriver
import pl.dmq.peering.session.screen.pointer.ScreenSize
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.session.screen.viewport.ViewRect
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.MouseButton
import pl.dmq.peering.wire.MouseDown
import pl.dmq.peering.wire.MouseMove
import pl.dmq.peering.wire.MouseUp
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.PixelSize
import pl.dmq.peering.wire.Scroll

/** A 1000 by 500 picture on a 500 by 500 dp canvas: it is drawn from 125 to 375 down the canvas. */
class RemoteCanvasPresenterTest {
    private val sink = RecordingCommandSink()
    private val driver = PointerDriver(sink::send, { ScreenSize(1000.0, 500.0) }, { 1.0 })
    private val presenter = RemoteCanvasPresenter(driver).apply {
        onCanvasSized(500.0, 500.0)
        onPictureChanged(PixelSize(1000.0, 500.0))
    }

    private fun tap(x: Double, y: Double) {
        presenter.onPointerDown(1, x, y, 0)
        presenter.onPointerUp(1, x, y, 80)
    }

    private fun moveTo(x: Double, y: Double) = presenter.onPointersMoved(mapOf(1 to ViewPoint(x, y)))

    private fun click(button: MouseButton) = listOf(MouseDown(button), MouseUp(button))

    @Test
    fun `a tap clicks where it landed on the picture and leaves a ring`() {
        tap(250.0, 250.0)

        assertEquals(listOf(MouseMove(NormalizedPoint(0.5, 0.5))) + click(MouseButton.LEFT), sink.sent)
        assertEquals(ViewPoint(250.0, 250.0), presenter.state.value.tap?.at)
    }

    @Test
    fun `a tap the screen uses to close something does not reach the computer`() {
        presenter.onPictureTap = { true }

        tap(250.0, 250.0)

        assertTrue(sink.sent.isEmpty())
    }

    @Test
    fun `a finger moving over the picture moves the pointer from where it was and presses nothing`() {
        presenter.onPointerDown(1, 100.0, 200.0, 0)
        moveTo(150.0, 200.0)
        presenter.onPointerUp(1, 150.0, 200.0, 400)

        assertEquals(listOf(MouseMove(NormalizedPoint(0.6, 0.5))), sink.sent)
    }

    @Test
    fun `a tap on the lingering stick clicks at the pointer it moved`() {
        presenter.onPointerDown(1, 100.0, 200.0, 0)
        moveTo(150.0, 200.0)
        presenter.onPointerUp(1, 150.0, 200.0, 400)
        sink.sent.clear()

        tap(110.0, 210.0)

        assertEquals(MouseMove(NormalizedPoint(0.6, 0.5)), sink.sent.first())
    }

    @Test
    fun `upright a held finger presses under itself and drags there`() {
        presenter.onPointerDown(1, 250.0, 250.0, 0)
        presenter.onHoldElapsed(400)
        moveTo(375.0, 250.0)
        presenter.onPointerUp(1, 375.0, 250.0, 900)

        assertEquals(MouseDown(MouseButton.LEFT), sink.sent[1])
        assertEquals(MouseMove(NormalizedPoint(0.75, 0.5)), sink.sent[2])
        assertEquals(MouseUp(MouseButton.LEFT), sink.sent.last())
    }

    @Test
    fun `sideways a held finger presses at the pointer and drags it along`() {
        presenter.sideways = { true }

        presenter.onPointerDown(1, 100.0, 200.0, 0)
        presenter.onHoldElapsed(400)
        moveTo(150.0, 200.0)

        assertEquals(MouseMove(NormalizedPoint(0.5, 0.5)), sink.sent.first())
        assertEquals(MouseMove(NormalizedPoint(0.6, 0.5)), sink.sent.last())
        assertTrue(presenter.state.value.dragging)
    }

    @Test
    fun `a cancelled touch releases what was held`() {
        presenter.onPointerDown(1, 250.0, 250.0, 0)
        presenter.onHoldElapsed(400)

        presenter.cancelPointers()

        assertEquals(MouseUp(MouseButton.LEFT), sink.sent.last())
    }

    @Test
    fun `two fingers tapped right click where the first one is`() {
        presenter.onPointerDown(1, 250.0, 250.0, 0)
        presenter.onPointerDown(2, 300.0, 250.0, 10)
        presenter.onPointerUp(1, 250.0, 250.0, 90)
        presenter.onPointerUp(2, 300.0, 250.0, 95)

        assertEquals(listOf(MouseMove(NormalizedPoint(0.5, 0.5))) + click(MouseButton.RIGHT), sink.sent)
    }

    private fun pairUp(dy: Double) {
        presenter.onPointerDown(1, 200.0, 250.0, 0)
        presenter.onPointerDown(2, 300.0, 250.0, 10)
        presenter.onPointersMoved(mapOf(1 to ViewPoint(200.0, 250.0 + dy), 2 to ViewPoint(300.0, 250.0 + dy)))
    }

    @Test
    fun `two fingers scroll a fitted picture's computer`() {
        pairUp(-30.0)

        assertEquals(listOf(Scroll(0.0, -60.0)), sink.sent)
    }

    @Test
    fun `two fingers move a zoomed picture instead of scrolling`() {
        presenter.zoomPicture(3.0, ViewPoint(250.0, 250.0))
        presenter.endZoom()

        pairUp(-30.0)

        assertTrue(sink.sent.isEmpty())
        assertEquals(-30.0, presenter.state.value.panY, 0.5)
    }

    @Test
    fun `a zoomed picture slides after a pointer steered toward its edge`() {
        presenter.visibleArea = { ViewRect(0.0, 0.0, 500.0, 500.0) }
        presenter.zoomPicture(4.0, ViewPoint(250.0, 250.0))
        presenter.endZoom()

        driver.moveByShare(0.2, 0.0)

        // The pointer would be drawn at 650; 15% of the screen is kept clear, so it comes back to 425.
        assertEquals(-225.0, presenter.state.value.panX, 0.5)
        assertEquals(425.0, presenter.state.value.pointer!!.x, 0.5)
    }

    @Test
    fun `a tap near the edge of a zoomed picture leaves it where it is`() {
        presenter.visibleArea = { ViewRect(0.0, 0.0, 500.0, 500.0) }
        presenter.zoomPicture(4.0, ViewPoint(250.0, 250.0))
        presenter.endZoom()

        tap(495.0, 250.0)

        assertEquals(0.0, presenter.state.value.panX, 0.0)
    }

    @Test
    fun `three fingers swipe and nothing else happens`() {
        var swiped: TrackpadSwipe? = null
        presenter.onSwiped = { swiped = it }
        for (id in 1..3) presenter.onPointerDown(id, 100.0 + 50 * id, 200.0, 0)

        presenter.onPointersMoved((1..3).associateWith { ViewPoint(200.0 + 50 * it, 200.0) })
        for (id in 1..3) presenter.onPointerUp(id, 200.0 + 50 * id, 200.0, 200)

        assertEquals(TrackpadSwipe.RIGHT, swiped)
        assertTrue(sink.sent.isEmpty())
    }

    private val left = CaptureSource.Window(1)
    private val right = CaptureSource.Window(2)

    @Test
    fun `in an arrangement a tap opens the tile and nothing is clicked`() {
        val opened = mutableListOf<CaptureSource>()
        presenter.onTileTapped = { opened += it }
        presenter.setMosaic(mosaicOf(left, right))

        tap(400.0, 250.0)

        assertEquals(listOf<CaptureSource>(right), opened)
        assertTrue(sink.sent.isEmpty())
    }

    @Test
    fun `a held tile is carried to another place and dropped there`() {
        val moves = mutableListOf<Pair<Int, Int>>()
        presenter.onTileMoved = { from, to -> moves += from to to }
        presenter.setMosaic(mosaicOf(left, right))

        presenter.onPointerDown(1, 100.0, 250.0, 0)
        presenter.onHoldElapsed(400)
        moveTo(400.0, 250.0)
        presenter.onPointerUp(1, 400.0, 250.0, 900)

        assertEquals(listOf(0 to 1), moves)
        assertNull(presenter.state.value.drag)
        assertTrue(sink.sent.isEmpty())
    }
}
