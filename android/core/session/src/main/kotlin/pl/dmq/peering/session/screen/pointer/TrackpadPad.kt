package pl.dmq.peering.session.screen.pointer

import pl.dmq.peering.session.screen.gesture.PictureTouch
import pl.dmq.peering.session.screen.gesture.TouchGesture
import pl.dmq.peering.session.screen.viewport.ViewSize
import pl.dmq.peering.wire.MouseButton

/** The picture a trackpad can move and zoom, where there is one on screen. */
interface PadPicture {
    val isZoomed: Boolean
    fun pan(by: ViewSize)
    fun zoom(factor: Double)
    fun endZoom()
}

/**
 * A trackpad surface: one finger moves the pointer, a tap clicks, two fingers scroll, zoom or right click, a hold and a
 * move drags, three fingers swipe. Positions are dp, already turned the way the person holds the phone.
 */
class TrackpadPad(
    private val driver: PointerDriver,
    private val picture: PadPicture? = null,
    private val onSwipe: (ViewSize) -> Unit,
) {
    var size = ScreenSize.ZERO
    private var pairPans = false

    val touch = PictureTouch((TrackpadEngine.DRAG_HOLD_SECONDS * MILLIS).toLong(), pinches = picture != null, heard = ::on)

    private fun on(gesture: TouchGesture) {
        when (gesture) {
            is TouchGesture.Tap -> driver.click(MouseButton.LEFT)
            is TouchGesture.SecondaryTap -> driver.click(MouseButton.RIGHT)
            is TouchGesture.Drag -> move(gesture.delta)
            is TouchGesture.HoldStart -> driver.beginPadDrag()
            is TouchGesture.HoldMove -> move(gesture.delta)
            TouchGesture.HoldEnd -> driver.endPadDrag()
            is TouchGesture.PairStart -> pairPans = picture?.isZoomed == true
            is TouchGesture.PairDrag -> pairDragged(gesture.delta)
            is TouchGesture.Pinch -> picture?.let {
                it.zoom(gesture.factor)
                it.pan(gesture.drift)
            }
            TouchGesture.PinchEnd -> picture?.endZoom()
            is TouchGesture.Swipe -> onSwipe(gesture.travel)
            is TouchGesture.Stick, is TouchGesture.LiftStart, is TouchGesture.LiftMove, TouchGesture.LiftEnd -> Unit
        }
    }

    private fun move(delta: ViewSize) = driver.movePad(ScreenSize(delta.width, delta.height), size)

    private fun pairDragged(delta: ViewSize) {
        if (pairPans) picture?.pan(delta) else driver.scroll(delta.width, delta.height)
    }

    private companion object {
        const val MILLIS = 1000.0
    }
}
