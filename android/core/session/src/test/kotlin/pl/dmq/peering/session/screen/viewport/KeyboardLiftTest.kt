package pl.dmq.peering.session.screen.viewport

import org.junit.Assert.assertEquals
import org.junit.Test

class KeyboardLiftTest {
    private val phone = ViewSize(402.0, 874.0)
    private val wide = ViewSize(1600.0, 1000.0)

    private fun lift(zoom: Double = 1.0, pixels: ViewSize = wide, visibleBottom: Double = 500.0, gap: Double? = null) =
        CanvasViewport.keyboardLift(phone, pixels, zoom, 62.0, visibleBottom, gap)

    private fun zoomedLift(zoom: Double) = CanvasViewport.zoomedKeyboardLift(phone, wide, zoom, 0.0, 500.0)

    @Test
    fun `a wide picture is centred in the space above the keyboard bar, not pushed to the top`() {
        assertEquals(156.0, lift(), 0.001)
    }

    @Test
    fun `with a gap given, the picture rests that far above the sheet`() {
        assertEquals(72.625, lift(gap = 10.0), 0.001)
    }

    @Test
    fun `when the space is shorter than the picture, its top goes to the safe area`() {
        assertEquals(249.375, lift(visibleBottom = 250.0), 0.001)
    }

    @Test
    fun `a picture that fills the height, or one zoomed in, stays put`() {
        assertEquals(0.0, lift(pixels = phone), 0.0)
        assertEquals(0.0, lift(zoom = 2.0), 0.0)
    }

    @Test
    fun `a zoomed picture moves up by what the keyboard covers`() {
        assertEquals(374.0, zoomedLift(4.0), 0.001)
    }

    @Test
    fun `a zoomed picture stops when its bottom edge reaches the bar`() {
        assertEquals(188.25, zoomedLift(2.0), 0.001)
    }
}
