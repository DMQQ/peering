package pl.dmq.peering.feature.remote

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.feature.sessionmode.TrackpadSwipe
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.MosaicLayout
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.session.video.PictureIdentity
import pl.dmq.peering.wire.PixelSize
import pl.dmq.peering.wire.PointerAction
import pl.dmq.peering.wire.Scroll
import pl.dmq.peering.wire.TrackpadModel

/**
 * Turns pointer events on the canvas into commands for the Mac. One finger drives the cursor (trackpad) or places it
 * on the picture (direct). Two fingers either pinch to zoom the view, or scroll the Mac when they do not pinch.
 * A held finger or a two finger tap right clicks in direct mode, and three or four fingers swipe between desktops in
 * either control mode. Pointer positions are canvas pixels. Not thread safe: the caller delivers events in order from one thread.
 */
class RemoteCanvasPresenter(
    private val sink: CommandSink,
    mode: InputMode,
    private val cursor: () -> NormalizedPoint = { NormalizedPoint(0.5, 0.5) },
) {
    private val uiState = MutableStateFlow(CanvasUiState.INITIAL)
    val state: StateFlow<CanvasUiState> = uiState.asStateFlow()

    private var mode = mode
    private var mosaic: MosaicLayout? = null
    private val taps = MosaicTapDetector()
    private val lift = MosaicLift()
    private val gestures = PictureGestures()
    internal val view = CanvasView()
    private val direct = DirectTouch({ trackpad }, view::directPoint, ::modelUnits, ::emit)

    /** Called with a three or four finger swipe made while the Mac is being controlled. */
    var onSwiped: ((TrackpadSwipe) -> Unit)? = null

    /** Called with the source of the tile a tap landed on while a mosaic is up. */
    var onTileTapped: ((CaptureSource) -> Unit)? = null

    /** Called when a lifted tile is dropped on another place, with the place it came from and the one it went to. */
    var onTileMoved: ((from: Int, to: Int) -> Unit)? = null
    private var trackpad: TrackpadModel? = null
    private val pointers = LinkedHashMap<Int, CanvasPoint>()
    private val pinch = PinchTracker()

    fun setMode(next: InputMode) {
        if (next == mode) return
        direct.letGo()
        mode = next
    }

    /** While a mosaic is up the canvas only views: one finger pans, two zoom, and a tap on a tile opens that tile. */
    fun setMosaic(next: MosaicLayout?) {
        if (next == mosaic) return
        direct.letGo()
        mosaic = next
        lift.cancel()
        publish()
    }

    /** Milliseconds until a press on a tile counts as held, or null when none is waiting. */
    fun holdRemaining(nowMs: Long): Long? = when {
        mosaic != null -> lift.remaining(nowMs)
        effectiveMode == InputMode.DIRECT && direct.pending != null -> gestures.holdRemaining(nowMs)
        else -> null
    }

    fun setPixelsPerDp(density: Double) {
        gestures.pixelsPerDp = density
    }

    /** The waiting press has been held long enough: lifts the tile under it, or right clicks. True when either happened. */
    fun onHoldElapsed(nowMs: Long): Boolean {
        if (mosaic == null) {
            if (effectiveMode != InputMode.DIRECT || direct.pending == null) return false
            val at = gestures.holdElapsed(nowMs) ?: return false
            return direct.rightClick(at)
        }
        val at = lift.waitingPoint() ?: return false
        val index = tileAt(at.x, at.y) ?: return false
        return lift.lift(index).also { if (it) publish() }
    }

    private val effectiveMode: InputMode get() = if (mosaic != null) InputMode.OBSERVE else mode

    fun onCanvasSized(width: Double, height: Double) {
        if (width <= 0 || height <= 0) return
        if (!view.sized(CanvasSize(width, height))) return
        direct.letGo()
        trackpad = TrackpadModel(width, height)
        pointers.clear()
        gestures.cancel()
        lift.cancel()
        pinch.stop()
        publish()
    }

    /**
     * Takes the picture now on screen. Returns whether the zoom survives it: it does for the same source at the same
     * shape, only encoded larger or smaller, and not for another source or shape, which the caller then fits again.
     */
    fun onPictureChanged(next: PixelSize?, identity: PictureIdentity? = null): Boolean {
        val survives = view.pictureChanged(next, identity)
        publish()
        return survives
    }

    /** Fills the canvas or fits the picture to it, as the screen's fill setting says. */
    fun fit(fillsScreen: Boolean) = if (fillsScreen) fillCanvas() else fitToCanvas()

    /** Returns the view to fitted and unzoomed, as the fit control does. */
    fun fitToCanvas() {
        view.fitToCanvas()
        publish()
    }

    /** Zooms until the picture covers the whole canvas, as far as the zoom limit allows, about the canvas centre. */
    fun fillCanvas() {
        view.fillCanvas()
        publish()
    }

    /** Puts the picture at [next], as the caret follower does while typing. */
    internal fun placeViewport(next: CanvasViewport) {
        view.place(next)
        publish()
    }

    /** One wheel notch of zoom about the canvas centre, positive zooming in. */
    fun zoomByNotch(notches: Int) {
        view.zoomByNotch(notches)
        publish()
    }

    fun onPointerDown(id: Int, x: Double, y: Double, timeMs: Long) {
        val model = trackpad ?: return
        pointers[id] = CanvasPoint(x, y)
        gestures.down(id, x, y, timeMs)
        if (gestures.swiping) {
            beginSwipe()
            return
        }
        if (mosaic != null) {
            taps.down(id, x, y, timeMs, pointers.size)
            if (pointers.size > 1 && lift.drag != null) {
                lift.cancel()
                publish()
            }
            lift.down(id, x, y, timeMs, pointers.size)
        }
        when {
            effectiveMode == InputMode.TRACKPAD -> {
                if (pointers.size == 1) cursor().let { model.syncCursor(it.x, it.y) }
                emit(model.onDown(id, x, y, timeMs))
            }
            effectiveMode == InputMode.DIRECT && pointers.size == 1 -> direct.touched(x, y)
        }
        if (pointers.size >= 2) direct.letGo()
        pinch.rebaseline(pointers.values)
    }

    fun onPointerMove(id: Int, x: Double, y: Double, timeMs: Long) {
        val model = trackpad ?: return
        val previous = pointers[id] ?: return
        pointers[id] = CanvasPoint(x, y)
        gestures.move(id, x, y)
        if (gestures.swiping || gestures.spent) return
        if (mosaic != null) {
            taps.move(id, x, y)
            lift.moved(id, x, y)
        }
        if (lift.holds(id)) {
            lift.follow(x, y, tileAt(x, y))
            publish()
            return
        }
        if (pointers.size >= 2) pinch.frameOf(pointers.values)?.let(::applyMultiTouch)
        when {
            effectiveMode == InputMode.OBSERVE -> if (pointers.size == 1) panBy(x - previous.x, y - previous.y)
            effectiveMode == InputMode.TRACKPAD -> {
                val actions = model.onMove(id, x, y, timeMs)
                if (!pinch.pinching) emit(actions)
            }
            pointers.size == 1 -> direct.moved(x, y, gestures.travelled)
        }
    }

    fun onPointerUp(id: Int, x: Double, y: Double, timeMs: Long) {
        val model = trackpad ?: return
        if (pointers.remove(id) == null) return
        val outcome = gestures.up(id, timeMs)
        if (gestures.swiping || gestures.spent) {
            if (outcome is PictureGestures.Outcome.Swipe && controlling) onSwiped?.invoke(outcome.direction)
            return
        }
        if (lift.holds(id)) {
            drop(id)
            pinch.rebaseline(pointers.values)
            return
        }
        if (mosaic != null) lift.release(id)
        if (mosaic != null && taps.up(id, x, y, timeMs, pointers.size)) openTileAt(x, y)
        when {
            effectiveMode == InputMode.TRACKPAD -> emit(model.onUp(id, x, y, timeMs))
            effectiveMode == InputMode.DIRECT && pointers.isEmpty() -> {
                direct.lifted(x, y)
                if (outcome is PictureGestures.Outcome.SecondaryClick) direct.rightClick(outcome.at)
            }
        }
        pinch.rebaseline(pointers.values)
    }

    /** Drops every finger with no click, releasing a held drag: for a gesture handed elsewhere or a pad going away. */
    fun cancelPointers() {
        val model = trackpad ?: return
        pointers.clear()
        gestures.cancel()
        direct.forget()
        pinch.stop()
        emit(model.cancel())
    }

    private val controlling: Boolean get() = effectiveMode != InputMode.OBSERVE

    /** Three fingers take the touch from the cursor, the pan and the zoom: whatever they had begun lets go unclicked. */
    private fun beginSwipe() {
        val model = trackpad ?: return
        pinch.stop()
        direct.letGo()
        emit(model.cancel())
        if (lift.drag != null) {
            lift.cancel()
            publish()
        }
    }

    private fun tileAt(x: Double, y: Double): Int? {
        val layout = mosaic ?: return null
        val fit = view.fitted() ?: return null
        return MosaicHit.tileAt(layout, view.viewport, fit, x, y)
    }

    /** One ask when the finger lifts, not one per seam it crossed: the order only settles when it is let go. */
    private fun drop(id: Int) {
        val carried = lift.release(id)
        publish()
        if (carried != null && carried.held != carried.target) onTileMoved?.invoke(carried.held, carried.target)
    }

    private fun openTileAt(x: Double, y: Double) {
        val index = tileAt(x, y) ?: return
        val layout = mosaic ?: return
        onTileTapped?.invoke(layout.tiles[index].source)
    }

    private fun applyMultiTouch(frame: PinchTracker.Frame) {
        val move = pinch.advance(frame)
        when {
            move.pinching -> {
                view.zoomAndPan(move.zoomFactor, frame.centroid, move.dx, move.dy)
                publish()
            }
            effectiveMode == InputMode.DIRECT -> sink.send(Scroll(move.dx, move.dy))
            effectiveMode == InputMode.OBSERVE -> panBy(move.dx, move.dy)
        }
    }

    private fun panBy(dx: Double, dy: Double) {
        view.panBy(dx, dy)
        publish()
    }


    /**
     * TrackpadModel's direct calls take canvas pixels and divide by the canvas size. The picture point is handed back
     * in canvas units so that division lands on the same fraction.
     */
    private fun modelUnits(point: NormalizedPoint): Pair<Double, Double> {
        val size = view.canvas ?: return 0.0 to 0.0
        return point.x * size.width to point.y * size.height
    }

    private fun publish() {
        val fit = view.fitted()
        fit?.let(view.viewport::displayed)?.let { shown -> trackpad?.sweep(shown.width, shown.height) }
        // The unzoomed rectangle: the canvas applies the viewport itself. Publishing the zoomed one zoomed the picture
        // twice and resized its SurfaceView on every frame of a pinch, which made zooming stutter and lag.
        uiState.value = CanvasUiState(view.viewport, fit, lift.drag)
    }

    private fun emit(actions: List<PointerAction>) {
        actions.flatMap { it.toCommands() }.forEach(sink::send)
    }
}
