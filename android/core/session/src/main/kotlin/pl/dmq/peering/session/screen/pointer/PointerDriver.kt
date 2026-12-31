package pl.dmq.peering.session.screen.pointer

import pl.dmq.peering.wire.MouseButton
import pl.dmq.peering.wire.MouseDown
import pl.dmq.peering.wire.MouseMove
import pl.dmq.peering.wire.MouseUp
import pl.dmq.peering.wire.NormalizedPoint
import pl.dmq.peering.wire.RemoteCommand
import pl.dmq.peering.wire.Scroll

/**
 * The computer's pointer as this phone drives it: where it is, what is held, and the commands every control sends for it.
 * Positions are absolute, so a network stall cannot leave the computer deciding where the pointer ends up. Not thread safe.
 */
class PointerDriver(
    private val send: (RemoteCommand) -> Unit,
    /** The computer's screen in its own points, or zero while it is unknown. */
    private val screen: () -> ScreenSize,
    private val speed: () -> Double,
) {
    /** Called after the pointer or what is held changed. */
    var onChanged: (() -> Unit)? = null

    /** Called after a finger steered the pointer from where it was. Not for a tap, which puts it under the finger, nor for the computer's own mouse. */
    var onSteered: (() -> Unit)? = null

    /** Called as a tap or a held pad presses a button, for the hand to feel. Not for the stick's buttons, which answer by themselves. */
    var onClicked: (() -> Unit)? = null
    var cursor = NormalizedPoint(0.5, 0.5)
        private set
    private var hasPlaced = false

    /** Grows with each click made away from the picture, which the ring at the pointer flashes for. */
    var clicks = 0
        private set
    var isDragLocked = false
        private set
    var isHoldDragging = false
        private set
    private var isPadDragging = false
    private val buttonsHeld = mutableSetOf<MouseButton>()

    val isHolding: Boolean get() = isHoldDragging || isPadDragging || isDragLocked || MouseButton.LEFT in buttonsHeld
    val isStickButtonHeld: Boolean get() = buttonsHeld.isNotEmpty()

    /** The computer's own report, taken only until this phone first places the pointer: a late one would pull it back. */
    fun adopt(reported: NormalizedPoint) {
        if (hasPlaced) return
        cursor = reported
        onChanged?.invoke()
    }

    private fun place(point: NormalizedPoint) {
        cursor = point
        hasPlaced = true
        send(MouseMove(cursor))
        onChanged?.invoke()
    }

    /** Moves by a share of the computer's screen, at the chosen speed. */
    fun moveByShare(width: Double, height: Double) {
        if (width == 0.0 && height == 0.0) return
        val x = (cursor.x + width * speed()).coerceIn(0.0, 1.0)
        val y = (cursor.y + height * speed()).coerceIn(0.0, 1.0)
        place(NormalizedPoint(x, y))
        onSteered?.invoke()
    }

    /** A finger's move across a pad, scaled by the pad's width so that up is worth as much as sideways. */
    fun movePad(delta: ScreenSize, pad: ScreenSize) {
        val points = screen()
        if (pad.width <= 0 || pad.height <= 0 || points.width <= 0 || points.height <= 0) return
        val share = ScreenSize(delta.width / pad.width, delta.height / pad.height)
        val travel = TrackpadEngine.travel(share, pad, points)
        moveByShare(
            travel.width * TrackpadEngine.DEFAULT_SENSITIVITY / points.width,
            travel.height * TrackpadEngine.DEFAULT_SENSITIVITY / points.height,
        )
    }

    /** A tap on the picture: the button goes down and up where the finger was. */
    fun tapAt(point: NormalizedPoint, button: MouseButton) {
        place(point)
        onClicked?.invoke()
        send(MouseDown(button))
        send(MouseUp(button))
    }

    /** A click at the pointer. A click's own release would let go of a locked button, so it ends the lock instead. */
    fun click(button: MouseButton) {
        if (button == MouseButton.LEFT && isDragLocked) return toggleDragLock()
        clicks++
        tapAt(cursor, button)
    }

    fun beginHoldDrag(at: NormalizedPoint?) {
        isHoldDragging = true
        place(at ?: cursor)
        send(MouseDown(MouseButton.LEFT))
        onChanged?.invoke()
    }

    fun holdDragTo(point: NormalizedPoint) = place(point)

    fun endHoldDrag() {
        if (!isHoldDragging) return
        isHoldDragging = false
        place(cursor)
        send(MouseUp(MouseButton.LEFT))
        onChanged?.invoke()
    }

    fun beginPadDrag() {
        if (isDragLocked || isPadDragging) return
        isPadDragging = true
        place(cursor)
        onClicked?.invoke()
        send(MouseDown(MouseButton.LEFT))
    }

    fun endPadDrag() {
        if (!isPadDragging || isDragLocked) return
        isPadDragging = false
        send(MouseUp(MouseButton.LEFT))
        onChanged?.invoke()
    }

    fun toggleDragLock() {
        isDragLocked = !isDragLocked
        isPadDragging = isDragLocked
        if (isDragLocked) place(cursor)
        send(if (isDragLocked) MouseDown(MouseButton.LEFT) else MouseUp(MouseButton.LEFT))
        onChanged?.invoke()
    }

    fun releaseDragLock() {
        if (isDragLocked) toggleDragLock()
    }

    /** One of the two buttons beside the stick, down for as long as it is touched. */
    fun stickButton(button: MouseButton, down: Boolean) {
        if (down) buttonsHeld += button else if (!buttonsHeld.remove(button)) return
        if (down) clicks++
        if (button == MouseButton.LEFT && down && isDragLocked) {
            buttonsHeld -= MouseButton.LEFT
            return toggleDragLock()
        }
        place(cursor)
        send(if (down) MouseDown(button) else MouseUp(button))
    }

    /** Lets go of everything, for a session or a screen going away. */
    fun releaseAll() {
        endHoldDrag()
        releaseDragLock()
        endPadDrag()
        buttonsHeld.toList().forEach { stickButton(it, down = false) }
    }

    /** Wheel notches, positive scrolling the computer's content down. */
    fun wheel(notches: Int) = send(Scroll(0.0, notches * WHEEL_PIXELS))

    /** Finger travel as two fingers on a fitted picture make it, in dp. */
    fun scroll(dx: Double, dy: Double) = send(Scroll(dx * PIXELS_PER_POINT, dy * PIXELS_PER_POINT))

    companion object {
        const val PIXELS_PER_POINT = 2.0
        const val WHEEL_PIXELS = 12 * PIXELS_PER_POINT
    }
}
