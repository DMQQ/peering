package pl.dmq.peering.feature.stage

import kotlin.math.max
import kotlin.math.min

/** Where the drawn Mac sits on the stage. The text rooms only limit its size, so it stays centred and does not move between the two loaders. */
internal object MacStageLayout {
    /** The room above and below the Mac that both loaders keep for their text, in dp. */
    const val TEXT_TOP_DP = 200f
    const val TEXT_BOTTOM_DP = 250f

    /** The gap from the bottom edge to the lowest control, in dp. */
    const val BOTTOM_INSET_DP = 32f

    private const val WIDTH_SHARE = 0.84f
    private const val COMPACT_WIDTH_SHARE = 0.44f
    private const val COMPACT_HEIGHT_SHARE = 0.72f
    private const val ASPECT = 1512f / 982f

    /** The lid, bezel and base take 12 percent more than the display's height. */
    private const val FRAME_HEIGHT_FACTOR = 1.12f

    /**
     * The display's width in dp: 84 percent of the screen's, or less when the text rooms leave no height for that.
     * A [compact] (sideways) screen has its text beside the Mac, so the rooms do not apply.
     */
    fun displayWidthDp(widthDp: Float, heightDp: Float, compact: Boolean = false): Float {
        if (compact) return min(widthDp * COMPACT_WIDTH_SHARE, heightDp * COMPACT_HEIGHT_SHARE / FRAME_HEIGHT_FACTOR * ASPECT)
        val halfRoom = max(min(heightDp / 2 - TEXT_TOP_DP, heightDp / 2 - TEXT_BOTTOM_DP), 0f)
        return min(widthDp * WIDTH_SHARE, halfRoom * 2 / FRAME_HEIGHT_FACTOR * ASPECT)
    }

    /** Where the Mac's middle is across the screen. */
    fun centreShare(compact: Boolean): Float = if (compact) 0.25f else 0.5f

    /** A screen wider than tall and too low for text above and below the Mac. */
    fun isCompact(widthDp: Float, heightDp: Float): Boolean = widthDp > heightDp && heightDp < 500f
}
