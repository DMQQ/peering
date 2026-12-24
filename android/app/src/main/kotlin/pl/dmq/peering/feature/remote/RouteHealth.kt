package pl.dmq.peering.feature.remote

/** The colour class of the status dot: caution while reconnecting or slow, green while streaming, red otherwise. */
enum class RouteHealth {
    GOOD,
    DEGRADED,
    BROKEN,
    ;

    companion object {
        fun of(state: SessionOverlayState): RouteHealth = when {
            state.reconnecting || state.slowConnection -> DEGRADED
            state.picture == PictureState.LIVE -> GOOD
            else -> BROKEN
        }
    }
}
