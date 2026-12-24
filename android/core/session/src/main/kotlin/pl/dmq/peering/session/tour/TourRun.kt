package pl.dmq.peering.session.tour

/** A first-run tour in progress: the steps whose controls were on screen when it started, and where it is (TourRun in Tour.swift). */
data class TourRun<T>(private val steps: List<T>, private val index: Int = 0) {
    val current: T get() = steps[index]
    val number: Int get() = index + 1
    val count: Int get() = steps.size

    /** Null once the last step has been read. */
    fun next(): TourRun<T>? = if (index + 1 < steps.size) copy(index = index + 1) else null

    /** Moves past steps whose control has gone. Null when none is left, which leaves the tour still owed. */
    fun skippingMissing(appearing: Set<T>): TourRun<T>? {
        val at = (index until steps.size).firstOrNull { steps[it] in appearing } ?: return null
        return copy(index = at)
    }

    companion object {
        fun <T> start(steps: List<T>, appearing: Set<T>): TourRun<T>? =
            steps.filter { it in appearing }.takeIf { it.isNotEmpty() }?.let { TourRun(it) }
    }
}
