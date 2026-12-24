package pl.dmq.peering.session.screen.pointer

import kotlin.math.hypot

/** The floating joystick is kept to the lower corners: anywhere else it came up under a finger that meant to tap. */
object StickZone {
    private const val WIDTH_SHARE = 0.3
    private const val TOP_SHARE = 0.45

    fun allows(origin: ScreenPoint, canvas: ScreenSize): Boolean {
        val fromSide = minOf(origin.x, canvas.width - origin.x)
        return fromSide <= canvas.width * WIDTH_SHARE && origin.y >= canvas.height * TOP_SHARE
    }

    fun hits(point: ScreenPoint, stickAt: ScreenPoint, diameter: Double): Boolean =
        hypot(point.x - stickAt.x, point.y - stickAt.y) <= diameter / 2

    /** The centre of the click buttons: across the screen from the stick, level with it, and wholly on screen. */
    fun clickButtons(origin: ScreenPoint, canvas: ScreenSize, size: ScreenSize): ScreenPoint = ScreenPoint(
        minOf(maxOf(canvas.width - origin.x, size.width / 2), canvas.width - size.width / 2),
        minOf(maxOf(origin.y, size.height / 2), canvas.height - size.height / 2),
    )
}
