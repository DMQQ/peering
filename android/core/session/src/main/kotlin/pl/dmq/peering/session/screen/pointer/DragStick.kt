package pl.dmq.peering.session.screen.pointer

import kotlin.math.hypot

/** The joystick drawn under a dragging finger: mounted where the drag started, its knob following as far as the rim. */
data class DragStick(
    val origin: ScreenPoint,
    /** From the middle of the stick to the middle of the knob. */
    val knob: ScreenSize,
    val isHeld: Boolean,
) {
    companion object {
        const val KNOB_TRAVEL = 30.0

        fun at(origin: ScreenPoint, finger: ScreenPoint?, travel: Double = KNOB_TRAVEL): DragStick {
            if (finger == null) return DragStick(origin, ScreenSize.ZERO, isHeld = false)
            val dx = finger.x - origin.x
            val dy = finger.y - origin.y
            val distance = hypot(dx, dy)
            val scale = if (distance > travel) travel / distance else 1.0
            return DragStick(origin, ScreenSize(dx * scale, dy * scale), isHeld = true)
        }
    }
}
