package pl.dmq.peering.feature.remote.ui

import android.view.Surface
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import pl.dmq.peering.feature.remote.PictureViewHolder
import pl.dmq.peering.feature.remote.RecordingCommandSink
import pl.dmq.peering.feature.remote.RemoteCanvas
import pl.dmq.peering.feature.remote.RemoteCanvasPresenter
import pl.dmq.peering.feature.remote.SurfaceListener
import pl.dmq.peering.session.screen.pointer.PointerDriver
import pl.dmq.peering.session.screen.pointer.ScreenSize
import pl.dmq.peering.wire.MouseMove
import pl.dmq.peering.wire.PixelSize

/** A 2560 by 1600 pixel tablet in landscape showing a 3024 by 1964 point Mac picture, touched through the real canvas. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "w1280dp-h800dp-land-xhdpi")
class RemoteCanvasTouchTest {
    @get:Rule val rule = createComposeRule()

    private val sink = RecordingCommandSink()
    private val presenter = RemoteCanvasPresenter(PointerDriver(sink::send, { ScreenSize.ZERO }, { 1.0 }))
    private val picture = PixelSize(3024.0, 1964.0)

    private object NoSurface : SurfaceListener {
        override fun onSurfaceAvailable(surface: Surface) = Unit
        override fun onSurfaceSizeChanged(width: Int, height: Int) = Unit
        override fun onSurfaceGone() = Unit
    }

    private fun show() {
        rule.setContent {
            Box(Modifier.fillMaxSize()) {
                RemoteCanvas(presenter, NoSurface, PictureViewHolder(), "Studio screen", Modifier.fillMaxSize())
            }
        }
        rule.runOnIdle { presenter.onPictureChanged(picture) }
        rule.waitForIdle()
    }

    @Test
    fun `a tap lands on the picture point under the finger anywhere on a letterboxed tablet canvas`() {
        show()
        val canvas = rule.runOnIdle { presenter.picture.canvas }
        val density = rule.density.density.toDouble()
        val scale = minOf(canvas.width / picture.width, canvas.height / picture.height)
        val width = picture.width * scale
        val height = picture.height * scale
        val left = (canvas.width - width) / 2
        val top = (canvas.height - height) / 2

        val aimed = listOf(0.02 to 0.02, 0.98 to 0.02, 0.02 to 0.98, 0.98 to 0.98, 0.5 to 0.5, 0.9 to 0.5, 0.1 to 0.5)
        aimed.forEach { (nx, ny) ->
            sink.sent.clear()
            rule.onRoot().performTouchInput { click(Offset(((left + nx * width) * density).toFloat(), ((top + ny * height) * density).toFloat())) }
            rule.waitForIdle()
            val move = sink.sent.filterIsInstance<MouseMove>().first()
            assertEquals("x for $nx", nx, move.to.x, 0.01)
            assertEquals("y for $ny", ny, move.to.y, 0.01)
        }
        assertTrue(canvas.width > canvas.height)
    }
}
