package pl.dmq.peering.session.screen.tour

/** The session screen's steps, in order. The dock and the rail are never both there. */
enum class TourTarget { PICTURE, STICK, SCROLL, DOCK, RAIL, KEYS }

/** One pass through the steps whose control was on screen when it began. */
data class TourRun(val steps: List<TourTarget>, private val index: Int = 0) {
    val current: TourTarget? get() = steps.getOrNull(index)
    val number: Int get() = (index + 1).coerceAtMost(steps.size)
    val count: Int get() = steps.size
    val isFinished: Boolean get() = index >= steps.size

    fun advanced(): TourRun = copy(index = index + 1)

    companion object {
        /** Null when nothing to point at is on screen, which is not a finished run: the tour is still owed. */
        fun start(appearing: Set<TourTarget>): TourRun? =
            TourTarget.entries.filter(appearing::contains).takeIf { it.isNotEmpty() }?.let { TourRun(it) }
    }
}
