package pl.dmq.peering.session.screen.pointer

/** When the stick under a dragging finger is drawn, and how long it stays. */
object StickPolicy {
    const val DIAMETER = 104.0
    const val KNOB_DIAMETER = 44.0
    const val LINGER_MILLIS = 3_000L

    /** Upright with the trackpad open there is a pointer control on screen already, and a mosaic takes no pointer. */
    fun shows(mosaic: Boolean, sideways: Boolean, trackpadOpen: Boolean): Boolean = !mosaic && (sideways || !trackpadOpen)

    fun hits(point: ScreenPoint, stickAt: ScreenPoint): Boolean = StickZone.hits(point, stickAt, DIAMETER)

    /** Sideways it keeps to the lower corners; upright it stays out from under a finger that is selecting. */
    fun mounts(origin: ScreenPoint, canvas: ScreenSize, sideways: Boolean, holding: Boolean): Boolean =
        if (sideways) StickZone.allows(origin, canvas) else !holding
}
