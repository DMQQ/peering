package pl.dmq.peering.session.screen.layout

import pl.dmq.peering.session.screen.pointer.ScreenSize

/**
 * The room a phone held sideways keeps at each side for its rails. A cutout's width is reserved on both sides though it
 * sits on one, so the trailing rail leaves that margin when the cutout is on the other.
 */
data class LandscapeSideInsets(
    /** From the screen's left edge to where the picture may start. */
    val leading: Double,
    /** From the screen's right edge to where the picture must stop. */
    val trailing: Double,
    /** How far past the safe area the trailing rail moves. */
    val trailingRailOutset: Double,
    /** What the trailing rail keeps to the edge of the area it is laid out in. */
    val trailingRailPadding: Double,
) {
    /**
     * The leading and trailing room a picture takes. The space between the rails is off the screen's middle, so a
     * picture narrow enough to clear both while centred stays centred.
     */
    fun around(pictureSize: ScreenSize?, screen: ScreenSize): Pair<Double, Double> {
        val widest = maxOf(leading, trailing)
        val centred = pictureSize != null && pictureSize.width > 0 && pictureSize.height > 0 &&
            screen.height * pictureSize.width / pictureSize.height <= screen.width - widest * 2
        return if (centred) widest to widest else leading to trailing
    }

    companion object {
        fun of(
            safeLeading: Double,
            safeTrailing: Double,
            housingIsTrailing: Boolean,
            railWidth: Double,
            gap: Double,
            edgeGap: Double,
        ): LandscapeSideInsets {
            val outset = if (housingIsTrailing) 0.0 else safeTrailing
            // At the screen's edge the rail needs more than the usual gap, or the rounded corner cuts into it.
            val padding = if (outset > 0) edgeGap else gap
            return LandscapeSideInsets(
                leading = safeLeading + gap + railWidth + gap,
                trailing = safeTrailing - outset + gap + railWidth + padding,
                trailingRailOutset = outset,
                trailingRailPadding = padding,
            )
        }
    }
}
