package pl.dmq.peering.session.connection

/** How a round trip reads to a person. The words are string resources of the screen that shows them. */
enum class LatencyQuality {
    Good,
    Fair,
    Poor,
    ;

    /** Good says nothing: a line that is always occupied cannot be told apart from a warning. */
    val isSilent: Boolean get() = this == Good

    companion object {
        const val FAIR_FROM_MILLISECONDS = 40.0

        /** Slow starts at 200 ms: 120 ms warned on ordinary relayed sessions. */
        const val POOR_FROM_MILLISECONDS = 200.0

        fun of(milliseconds: Double): LatencyQuality = when {
            milliseconds < FAIR_FROM_MILLISECONDS -> Good
            milliseconds < POOR_FROM_MILLISECONDS -> Fair
            else -> Poor
        }
    }
}
