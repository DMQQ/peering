package pl.dmq.peering.feature.stage

import kotlin.math.max
import kotlin.math.min

/** Where the drawn Mac sits on the stage. The text rooms only limit its size, so it stays centred and does not move between the two loaders. */
internal object MacStageLayout {
    /** The room above and below the Mac that the loaders keep for their text, in dp. */
    const val TEXT_TOP_DP = 150f
    const val TEXT_BOTTOM_DP = 200f

    /** The gap from the bottom edge to the lowest control, in dp. */
    const val BOTTOM_INSET_DP = 24f

    private const val WIDTH_SHARE = 0.84f
    private const val ASPECT = 1512f / 982f

    /** The lid, bezel and base take 12 percent more than the display's height. */
    private const val FRAME_HEIGHT_FACTOR = 1.12f

    /** The display's width in dp: 84 percent of the screen's, or less when the text rooms leave no height for that. */
    fun displayWidthDp(widthDp: Float, heightDp: Float, topReserveDp: Float, bottomReserveDp: Float): Float {
        val halfRoom = max(min(heightDp / 2 - topReserveDp, heightDp / 2 - bottomReserveDp), 0f)
        val displayHeight = min(widthDp * WIDTH_SHARE / ASPECT, halfRoom * 2 / FRAME_HEIGHT_FACTOR)
        return displayHeight * ASPECT
    }
}
