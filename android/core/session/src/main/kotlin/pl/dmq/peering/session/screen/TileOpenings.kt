package pl.dmq.peering.session.screen

/** Which mosaic tiles never opened. A window the computer lists but will not capture answers a tap with no picture. */
class TileOpenings {
    private var arrangement = emptySet<String>()
    private val dead = mutableSetOf<String>()

    /** False for a tile that already failed in this arrangement. A new set of [tiles] is tried afresh. */
    fun mayOpen(tiles: Set<String>, tile: String): Boolean {
        if (tiles != arrangement) {
            arrangement = tiles
            dead.clear()
        }
        return tile !in dead
    }

    /** True when the wait ran out on a picture that is not [tile]'s, and the arrangement should come back. */
    fun gaveNothing(tile: String, shownSourceId: String?): Boolean {
        if (shownSourceId == tile) return false
        dead += tile
        return true
    }

    companion object {
        /** Long, because a window on another desktop waits for the computer to switch there first. */
        const val WAIT_MILLIS = 3_000L
    }
}
