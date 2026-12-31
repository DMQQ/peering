package pl.dmq.peering.feature.remote

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.feature.sessionmode.TrackpadSwipe
import pl.dmq.peering.session.screen.gesture.PictureTouch
import pl.dmq.peering.session.screen.gesture.TouchGesture
import pl.dmq.peering.session.screen.pointer.DragStick
import pl.dmq.peering.session.screen.pointer.PointerDriver
import pl.dmq.peering.session.screen.pointer.ScreenPoint
import pl.dmq.peering.session.screen.pointer.ScreenSize
import pl.dmq.peering.session.screen.pointer.StickPolicy
import pl.dmq.peering.session.screen.viewport.CanvasGeometry
import pl.dmq.peering.session.screen.viewport.ViewPoint
import pl.dmq.peering.session.screen.viewport.ViewRect
import pl.dmq.peering.session.video.PictureIdentity
import pl.dmq.peering.session.screen.viewport.ViewSize
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.MosaicLayout
import pl.dmq.peering.wire.MouseButton
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.PixelSize

/**
 * Turns what fingers did on the picture into the pointer's moves and the picture's. One finger steers the computer's
 * pointer, two zoom and scroll, three or four swipe between desktops. Positions are dp. Not thread safe.
 */
class RemoteCanvasPresenter(
    private val driver: PointerDriver,
    internal val picture: CanvasPicture = CanvasPicture(),
) {
    private val uiState = MutableStateFlow(CanvasUiState())
    val state: StateFlow<CanvasUiState> = uiState.asStateFlow()

    private val touch = PictureTouch(heard = ::onGesture)
    private var mosaic: MosaicLayout? = null
    private var drag: MosaicDrag? = null
    private var stick: DragStick? = null
    private var tap: TapRing? = null
    private var taps = 0
    private var pairPans = false
    private var stickScrolls = 0
    private var pictureIdentity: PictureIdentity? = null

    /** Whether the phone is sideways, which steers a held drag from the pointer instead of from under the finger. */
    var sideways: () -> Boolean = { false }

    /** Whether the stick under a dragging finger may be drawn now. */
    var stickAllowed: () -> Boolean = { true }

    /** The part of the canvas nothing covers right now, which a steered pointer is kept inside, or null when there is none. */
    var visibleArea: () -> ViewRect? = { null }

    /** Called for a tap before it reaches the computer; true when the screen used it to put something away. */
    var onPictureTap: (() -> Boolean)? = null
    var onSwiped: ((TrackpadSwipe) -> Unit)? = null

    /** Called with the source of the tile a tap landed on while a mosaic is up. */
    var onTileTapped: ((CaptureSource) -> Unit)? = null

    /** Called when a lifted tile is dropped on another place, with the place it came from and the one it went to. */
    var onTileMoved: ((from: Int, to: Int) -> Unit)? = null

    init {
        driver.onChanged = ::publish
        driver.onSteered = ::followPointer
    }

    fun setMosaic(next: MosaicLayout?) {
        if (next == mosaic) return
        touch.cancel()
        mosaic = next
        touch.arranging = next != null
        drag = null
        stick = null
        publish()
    }

    fun onPointerDown(id: Int, x: Double, y: Double, timeMs: Long) = touch.down(id, ViewPoint(x, y), timeMs)

    fun onPointersMoved(moved: Map<Int, ViewPoint>) = touch.move(moved)

    fun onPointerUp(id: Int, x: Double, y: Double, timeMs: Long) = touch.up(id, ViewPoint(x, y), timeMs)

    /** Drops every finger with no click, releasing a held drag: the system took the touch. */
    fun cancelPointers() = touch.cancel()

    fun holdRemaining(nowMs: Long): Long? = touch.holdRemaining(nowMs)

    /** True when the finger is now held, which the phone taps back for. */
    fun onHoldElapsed(nowMs: Long): Boolean = touch.holdElapsed(nowMs)

    /** A mouse moving over the picture with nothing pressed. */
    fun onHover(x: Double, y: Double) {
        if (mosaic != null) return
        picture.normalized(ViewPoint(x, y))?.let(driver::holdDragTo)
    }

    /** A wheel or a two finger scroll of a physical pointer: it moves a zoomed picture and scrolls the computer otherwise. */
    fun onPointerScroll(dx: Double, dy: Double) {
        if (picture.isZoomed) panPicture(ViewSize(dx, dy)) else if (mosaic == null) driver.scroll(dx, dy)
    }

    fun onSecondaryButton(x: Double, y: Double) = tapped(ViewPoint(x, y), MouseButton.RIGHT)

    fun onCanvasSized(width: Double, height: Double) = publishAfter { picture.sized(ViewSize(width, height)) }

    fun surround(surroundings: Surroundings) = publishAfter { picture.surround(surroundings) }

    /** Returns whether the zoom survives the new picture: it does for the same source at the same shape, encoded larger or smaller. */
    fun onPictureChanged(pixels: PixelSize?, identity: PictureIdentity? = null): Boolean {
        val before = pictureIdentity
        pictureIdentity = identity
        val survives = before != null && identity != null && before.change(identity) != PictureIdentity.Change.Replaced
        picture.pictureChanged(pixels?.let { ViewSize(it.width, it.height) }, survives)
        publish()
        return survives
    }

    /** Takes the picture where showing the computer's text [caret] needs it. */
    fun followCaret(caret: NormalizedPoint, pointWidth: Double, visible: ViewRect) = publishAfter { picture.follow(caret, pointWidth, visible) }

    private fun followPointer() {
        if (mosaic != null) return
        visibleArea()?.let { publishAfter { picture.follow(driver.cursor, it) } }
    }

    fun resumeCaretFollow() = publishAfter { picture.machine.resumeCaretFollow() }

    fun endCaretFollow() = publishAfter { picture.machine.endCaretFollow() }

    fun tick(seconds: Double) = publishAfter { picture.machine.tick(seconds) }

    fun fitToCanvas() = publishAfter { picture.machine.reset() }

    fun zoomPicture(factor: Double, centre: ViewPoint) = publishAfter { picture.machine.pinch(factor, centre) }

    fun endZoom() = publishAfter { picture.machine.endPinch() }

    fun panPicture(by: ViewSize) = publishAfter { picture.machine.pan(by) }

    /** Where a pinch made off the picture zooms about: the computer's pointer as drawn. */
    fun pointerAnchor(): ViewPoint = picture.anchor(driver.cursor)

    /** One of the two buttons beside the stick. */
    fun stickButton(button: MouseButton, down: Boolean) = driver.stickButton(button, down)

    fun stickScroll(notches: Int) {
        driver.wheel(notches)
        stickScrolls++
        publish()
    }

    fun wheel(notches: Int) = driver.wheel(notches)

    fun dropStick() {
        stick = null
        publish()
    }

    private fun onGesture(gesture: TouchGesture) {
        when (gesture) {
            is TouchGesture.Tap -> tapped(gesture.at, MouseButton.LEFT)
            is TouchGesture.SecondaryTap -> tapped(gesture.at, MouseButton.RIGHT)
            is TouchGesture.Drag -> steer(gesture.delta)
            is TouchGesture.Stick -> moveStick(gesture.origin, gesture.finger)
            is TouchGesture.HoldStart -> beginHold(gesture.at)
            is TouchGesture.HoldMove -> moveHold(gesture.at, gesture.delta)
            TouchGesture.HoldEnd -> driver.endHoldDrag()
            is TouchGesture.PairStart -> pairPans = picture.isZoomed
            is TouchGesture.PairDrag -> pairDragged(gesture.delta)
            is TouchGesture.Pinch -> publishAfter {
                picture.machine.pinch(gesture.factor, gesture.centre)
                picture.machine.pan(gesture.drift)
            }
            TouchGesture.PinchEnd -> endZoom()
            is TouchGesture.Swipe -> swiped(gesture.travel)
            is TouchGesture.LiftStart -> lift(gesture.at)
            is TouchGesture.LiftMove -> carry(gesture.at)
            TouchGesture.LiftEnd -> drop()
        }
    }

    private fun tapped(at: ViewPoint, button: MouseButton) {
        if (button == MouseButton.LEFT && onPictureTap?.invoke() == true) return
        mosaic?.let { layout ->
            if (button == MouseButton.LEFT) tileAt(at)?.let { onTileTapped?.invoke(layout.tiles[it].source) }
            return
        }
        val onStick = stick?.takeIf { stickAllowed() }?.let { StickPolicy.hits(ScreenPoint(at.x, at.y), it.origin) } == true
        val target = if (onStick) driver.cursor else picture.normalized(at) ?: return
        tap = TapRing(++taps, at)
        driver.tapAt(target, button)
    }

    private fun steer(delta: ViewSize) {
        if (mosaic != null) return
        val share = picture.share(delta)
        driver.moveByShare(share.width, share.height)
    }

    private fun moveStick(origin: ViewPoint, finger: ViewPoint?) {
        val canvas = picture.canvas
        val at = ScreenPoint(origin.x, origin.y)
        val mounts = StickPolicy.mounts(at, ScreenSize(canvas.width, canvas.height), sideways(), driver.isHolding)
        if (!stickAllowed() || !mounts) return
        stick = DragStick.at(at, finger?.let { ScreenPoint(it.x, it.y) })
        publish()
    }

    private fun beginHold(at: ViewPoint) {
        if (mosaic != null) return
        driver.beginHoldDrag(picture.normalized(at).takeUnless { sideways() })
    }

    private fun moveHold(at: ViewPoint, delta: ViewSize) {
        if (mosaic != null) return
        if (sideways()) steer(delta) else picture.normalized(at)?.let(driver::holdDragTo)
    }

    private fun pairDragged(delta: ViewSize) {
        if (pairPans) panPicture(delta) else if (mosaic == null) driver.scroll(delta.width, delta.height)
    }

    private fun swiped(travel: ViewSize) {
        TrackpadSwipe.of(travel.width, travel.height, 0.0)?.let { onSwiped?.invoke(it) }
    }

    private fun tileAt(at: ViewPoint): Int? {
        val layout = mosaic ?: return null
        return picture.normalized(at)?.let { layout.tileIndexAt(NormalizedPoint(it.x, it.y)) }
    }

    private fun lift(at: ViewPoint) {
        val index = tileAt(at) ?: return
        drag = MosaicDrag(index, index, at.x, at.y)
        publish()
    }

    /** A drag over a gap keeps the last place, or the highlight blinks at every seam. */
    private fun carry(at: ViewPoint) {
        drag = drag?.let { it.copy(x = at.x, y = at.y, target = tileAt(at) ?: it.target) }
        publish()
    }

    /** One ask when the finger lifts, not one per seam it crossed. */
    private fun drop() {
        val carried = drag
        drag = null
        publish()
        if (carried != null && carried.held != carried.target) onTileMoved?.invoke(carried.held, carried.target)
    }

    private inline fun publishAfter(change: () -> Unit) {
        change()
        publish()
    }

    internal fun publish() {
        uiState.value = CanvasUiState(
            zoom = picture.effective.zoom,
            magnification = picture.machine.drawn.zoom,
            panX = picture.effective.pan.width,
            panY = picture.effective.pan.height,
            picture = picture.fitted(),
            shown = picture.shown(),
            drag = drag,
            stick = stick,
            tap = tap,
            pointer = picture.point(driver.cursor),
            holding = driver.isHolding,
            dragging = driver.isDragLocked || driver.isHoldDragging,
            holdDragging = driver.isHoldDragging,
            clicks = driver.clicks,
            stickScrolls = stickScrolls,
            buttonsHeld = driver.isStickButtonHeld,
            moving = picture.machine.isMoving,
            caretReleased = picture.machine.caretIsReleased,
        )
    }
}
