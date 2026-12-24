package pl.dmq.peering.session.relay

/** A subscription's free intro phase: how long it is, and when the "it ends soon" notice is due. */
object FreeTrial {
    private const val DAYS_AHEAD = 2
    private const val MILLIS_PER_DAY = 86_400_000L
    private val period = Regex("P(?:(\\d+)W)?(?:(\\d+)D)?")

    /** An ISO 8601 period of weeks and days; null for any other unit, which no trial of ours uses. */
    fun days(isoPeriod: String): Int? {
        val (weeks, days) = period.matchEntire(isoPeriod)?.destructured ?: return null
        val total = (weeks.toIntOrNull() ?: 0) * 7 + (days.toIntOrNull() ?: 0)
        return total.takeIf { it > 0 }
    }

    /** The day of the trial the notice comes on; null for a trial too short to have one. */
    fun reminderDay(trialDays: Int): Int? = (trialDays - DAYS_AHEAD).takeIf { it > 0 }

    fun reminderAtMillis(startMillis: Long, trialDays: Int): Long? =
        reminderDay(trialDays)?.let { startMillis + it * MILLIS_PER_DAY }
}
