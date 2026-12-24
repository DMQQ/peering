package pl.dmq.peering.feature.remote

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.screen.pointer.PointerDriver
import pl.dmq.peering.session.screen.pointer.ScreenSize
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.session.video.PictureIdentity
import pl.dmq.peering.wire.PixelSize

class PictureIdentityZoomTest {
    private val presenter = RemoteCanvasPresenter(PointerDriver({}, { ScreenSize.ZERO }, { 1.0 })).apply { onCanvasSized(1000.0, 1000.0) }

    private fun identity(source: String?, width: Double, height: Double, moves: Boolean = false) =
        PictureIdentity(source, width, height, moves)

    private fun zoomedIn() {
        presenter.onPictureChanged(PixelSize(1920.0, 1080.0), identity("d1", 1920.0, 1080.0))
        presenter.zoomPicture(2.0, ViewPoint(500.0, 500.0))
        presenter.endZoom()
        assertTrue(presenter.state.value.zoom > 1.0)
    }

    @Test
    fun `the same source re-encoded at the same shape keeps the zoom`() {
        zoomedIn()
        val zoom = presenter.state.value.zoom

        val keeps = presenter.onPictureChanged(PixelSize(1280.0, 720.0), identity("d1", 1280.0, 720.0))

        assertTrue(keeps)
        assertEquals(zoom, presenter.state.value.zoom, 1e-9)
    }

    @Test
    fun `another source resets the zoom`() {
        zoomedIn()

        assertFalse(presenter.onPictureChanged(PixelSize(1920.0, 1080.0), identity("d2", 1920.0, 1080.0)))
    }

    @Test
    fun `the same source at another shape resets the zoom`() {
        zoomedIn()

        assertFalse(presenter.onPictureChanged(PixelSize(1000.0, 1000.0), identity("d1", 1000.0, 1000.0)))
    }

    @Test
    fun `a picture without an identity always resets`() {
        zoomedIn()

        assertFalse(presenter.onPictureChanged(PixelSize(1920.0, 1080.0), null))
    }
}
