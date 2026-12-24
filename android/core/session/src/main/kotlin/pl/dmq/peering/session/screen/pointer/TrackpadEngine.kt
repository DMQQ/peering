package pl.dmq.peering.session.screen.pointer

/**
 * Finger motion on a pad turned into the computer pointer's absolute position and button events. The view recognises
 * taps and drags; this keeps the cursor, the sensitivity and a button that must never be left down. Not thread safe.
 */
class TrackpadEngine(var sensitivity: Double = DEFAULT_SENSITIVITY) {
    sealed interface Event {
        data class Move(val x: Double, val y: Double) : Event
        data class Press(val right: Boolean) : Event
        data class Release(val right: Boolean) : Event
        data class Scroll(val dx: Double, val dy: Double) : Event
    }

    var x = 0.5
        private set
    var y = 0.5
        private set
    var isDragging = false
        private set

    /** The computer's own report of where the pointer is, so the first move starts from the truth. */
    fun adopt(x: Double, y: Double) {
        this.x = x.coerceIn(0.0, 1.0)
        this.y = y.coerceIn(0.0, 1.0)
    }

    fun move(dx: Double, dy: Double, padWidth: Double, padHeight: Double): List<Event> {
        if (padWidth <= 0 || padHeight <= 0) return emptyList()
        adopt(x + dx / padWidth * sensitivity, y + dy / padHeight * sensitivity)
        return listOf(Event.Move(x, y))
    }

    fun tap(): List<Event> = click(right = false)

    fun twoFingerTap(): List<Event> = click(right = true)

    fun beginDrag(): List<Event> {
        if (isDragging) return emptyList()
        isDragging = true
        return listOf(Event.Move(x, y), Event.Press(right = false))
    }

    /** Also what a cancelled touch calls: a button left down would turn every later move into a drag. */
    fun endDrag(): List<Event> {
        if (!isDragging) return emptyList()
        isDragging = false
        return listOf(Event.Release(right = false))
    }

    fun scroll(dx: Double, dy: Double): List<Event> =
        listOf(Event.Scroll(dx * SCROLL_PIXELS_PER_POINT, dy * SCROLL_PIXELS_PER_POINT))

    private fun click(right: Boolean) = listOf(Event.Move(x, y), Event.Press(right), Event.Release(right))

    companion object {
        /** A pad width of finger travel moves the pointer this many screen widths. */
        const val DEFAULT_SENSITIVITY = 1.4
        const val TAP_MAX_MOVEMENT = 10.0
        const val TAP_MAX_SECONDS = 0.25
        const val DRAG_HOLD_SECONDS = 0.3
        private const val SCROLL_PIXELS_PER_POINT = 2.0

        /**
         * What a finger's move across a pad is worth on the computer's screen. One scale for both axes, taken from the
         * pad's width: scaling each axis by its own length made upward travel worth more than sideways.
         */
        fun travel(padFraction: ScreenSize, padSize: ScreenSize, screen: ScreenSize): ScreenSize {
            if (padSize.width <= 0) return ScreenSize.ZERO
            return ScreenSize(
                padFraction.width * screen.width,
                padFraction.height * padSize.height / padSize.width * screen.width,
            )
        }
    }
}
