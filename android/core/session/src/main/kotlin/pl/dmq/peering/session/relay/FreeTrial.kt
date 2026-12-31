package pl.dmq.peering.session.relay

/** A subscription's free intro phase. */
object FreeTrial {
    private val period = Regex("P(?:(\\d+)W)?(?:(\\d+)D)?")

    /** An ISO 8601 period of weeks and days; null for any other unit, which no trial of ours uses. */
    fun days(isoPeriod: String): Int? {
        val (weeks, days) = period.matchEntire(isoPeriod)?.destructured ?: return null
        val total = (weeks.toIntOrNull() ?: 0) * 7 + (days.toIntOrNull() ?: 0)
        return total.takeIf { it > 0 }
    }
}
