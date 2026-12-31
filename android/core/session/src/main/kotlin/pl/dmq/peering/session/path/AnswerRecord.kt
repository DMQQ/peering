package pl.dmq.peering.session.path

/** How one address has been answering the echo. Times are monotonic seconds. */
internal class AnswerRecord {
    private val openQuestions = ArrayDeque<Double>()
    private val roundTrips = ArrayDeque<Double>()
    private var unbrokenSince: Double? = null

    var hasAnswered = false
        private set

    /** The median, so one slow answer does not decide. */
    val typicalRoundTrip: Double? get() = roundTrips.sorted().let { it.getOrNull(it.size / 2) }

    fun asked(now: Double) {
        endRunIfBroken(now)
        openQuestions += now
    }

    /** Which question it answers is not known here, so it closes the oldest: a lost one then shows a question later. */
    fun answered(roundTrip: Double?, now: Double) {
        endRunIfBroken(now)
        openQuestions.removeFirstOrNull()
        hasAnswered = true
        if (unbrokenSince == null) unbrokenSince = now
        if (roundTrip != null) roundTrips += roundTrip
        if (roundTrips.size > ROUND_TRIPS_KEPT) roundTrips.removeFirst()
    }

    fun hasKeptAnswering(now: Double): Boolean = !hasLostAQuestion(now) && unbrokenSince?.let { now - it >= PROVEN_AFTER } == true

    private fun hasLostAQuestion(now: Double): Boolean = openQuestions.firstOrNull()?.let { now - it > ANSWER_PATIENCE } == true

    private fun endRunIfBroken(now: Double) {
        if (!hasLostAQuestion(now)) return
        unbrokenSince = null
        roundTrips.clear()
        openQuestions.removeAll { now - it > ANSWER_PATIENCE }
    }

    private companion object {
        /** Every question answered for this long: at four a second, twelve answers in a row. */
        const val PROVEN_AFTER = 3.0

        /** A question this old without an answer was lost, or answered too late to count. */
        const val ANSWER_PATIENCE = 1.0
        const val ROUND_TRIPS_KEPT = 5
    }
}
