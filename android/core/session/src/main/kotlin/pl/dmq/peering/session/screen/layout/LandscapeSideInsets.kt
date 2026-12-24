package pl.dmq.peering.session.screen.layout

/**
 * The room a phone held sideways keeps at each side for its rails, in dp. The same margin is reserved for the camera housing
 * on both sides though it sits on one, so the trailing rail leaves it when the housing is on the other.
 */
class LandscapeSideInsets(
    safeLeading: Double,
    safeTrailing: Double,
    housingIsTrailing: Boolean,
    railWidth: Double,
    gap: Double,
    edgeGap: Double,
) {
    /** How far past the safe area the trailing rail moves. */
    val trailingRailOutset: Double = if (housingIsTrailing) 0.0 else safeTrailing

    /** From the screen's left edge to where the picture may start. */
    val leading: Double = safeLeading + gap + railWidth + gap

    /** What the trailing rail keeps to the screen's edge. At the edge it needs more, or the rounded corner cuts into it. */
    val trailingRailPadding: Double = if (trailingRailOutset > 0) edgeGap else gap

    /** From the screen's right edge to where the picture must stop. */
    val trailing: Double = safeTrailing - trailingRailOutset + gap + railWidth + trailingRailPadding

    /** The room a picture takes at each side. One narrow enough to clear both rails while centred stays centred. */
    fun around(pictureWidth: Double, pictureHeight: Double, screenWidth: Double, screenHeight: Double): Pair<Double, Double> {
        val widest = maxOf(leading, trailing)
        val fitsCentred = pictureWidth > 0 && pictureHeight > 0 && screenHeight * pictureWidth / pictureHeight <= screenWidth - widest * 2
        return if (fitsCentred) widest to widest else leading to trailing
    }
}
