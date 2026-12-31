package pl.dmq.peering.session.connection

import kotlin.math.max
import kotlin.math.min

/** When a session leaves the path it is on, and how long a move may go unanswered before the session is replaced. Times are monotonic seconds. */
object CarryOverPolicy {
    /** One missed answer and half of the next, with pings every second: the least any path is given. */
    const val SILENCE_BEFORE_CARRYING_SECONDS = 1.5

    /** The most any path is given, so a dead one is left well inside the session's own limit. */
    const val LONGEST_SILENCE_BEFORE_CARRYING_SECONDS = 4.0

    /** From the session becoming ready: the path has measured nothing yet, so only one that delivers no packet at all is left. */
    const val SETTLING_GRACE_SECONDS = 5.0

    /** How long a move may take before the silence it causes is judged as the computer's again. */
    const val MOVE_WINDOW_SECONDS = 6.0

    /**
     * From the moment the moved path validates, when a ping goes at once: several relay round trips with no reply is a move the
     * host did not follow, and a fresh dial beats waiting out the silence limit.
     */
    const val ANSWER_AFTER_MOVE_SECONDS = 1.2

    /**
     * The same wait after a move from the relay onto a direct path, a little longer because the first ping can be lost in the
     * switch and a mobile round trip is slow. A host that stopped answering the control channel after such a move while its
     * route kept answering held the phone for the whole picture ceiling.
     */
    const val ANSWER_AFTER_DIRECT_MOVE_SECONDS = 2.0

    /** However slow the path: four pings unanswered after a move is a control channel only a redial has cured. */
    const val LONGEST_ANSWER_AFTER_MOVE_SECONDS = 4.0

    /**
     * How long a path whose answers take [roundTrip] may leave pings unanswered: the second between two pings and four round
     * trips, which is one lost ping and its retransmission.
     */
    fun silenceBeforeCarrying(roundTrip: Double?): Double {
        if (roundTrip == null) return SILENCE_BEFORE_CARRYING_SECONDS
        return min(LONGEST_SILENCE_BEFORE_CARRYING_SECONDS, max(SILENCE_BEFORE_CARRYING_SECONDS, 1 + 4 * roundTrip))
    }

    /** How long each of two pings after the app's return may go unanswered: four round trips and a little, never under what a computer next door is given. */
    fun answerAfterReturn(roundTripMillis: Double?): Double {
        if (roundTripMillis == null) return ANSWER_AFTER_RETURN_SECONDS
        return min(LONGEST_ANSWER_AFTER_RETURN_SECONDS, max(ANSWER_AFTER_RETURN_SECONDS, roundTripMillis * 4 / 1000 + 0.2))
    }

    private const val ANSWER_AFTER_RETURN_SECONDS = 0.5
    private const val LONGEST_ANSWER_AFTER_RETURN_SECONDS = 1.5

    enum class CarryReason {
        /** Nothing arrives on the path at all. */
        GONE,

        /** Packets arrive but pings have gone unanswered for as long as any path is given. */
        SLOW,
    }

    /** Why a path that has left pings unanswered for [silentFor] is given up, or null while it is kept. */
    fun carryReason(silentFor: Double, evidence: PathEvidence): CarryReason? {
        val allowed = silenceBeforeCarrying(evidence.roundTrip)
        if (silentFor < allowed) return null
        if (evidence.transportQuietFor == null || evidence.transportQuietFor >= allowed) return CarryReason.GONE
        if (evidence.settledFor != null && evidence.settledFor < SETTLING_GRACE_SECONDS) return null
        return CarryReason.SLOW.takeIf { silentFor >= LONGEST_SILENCE_BEFORE_CARRYING_SECONDS }
    }

    fun isMoving(startedAt: Double?, now: Double): Boolean = startedAt != null && now - startedAt < MOVE_WINDOW_SECONDS

    /** The wait for the first reply after a move: the next ping leaves within a second and its answer takes a round trip, doubled for a path that has measured little. */
    fun answerWindow(floorSeconds: Double, roundTrip: Double?): Double {
        if (roundTrip == null) return floorSeconds
        return min(LONGEST_ANSWER_AFTER_MOVE_SECONDS, max(floorSeconds, 1 + 2 * roundTrip))
    }

    /**
     * Whether a move reached its new path but the host has not answered since, for long enough to give up and redial. Only a
     * reply counts, one since [beganAt] when the move was the last of several: a keyframe queued before the move can still
     * arrive while its pongs never do, and such a session takes no input either. Packets still arriving at the end of the wait
     * are a path that answers late, so it runs on to [LONGEST_ANSWER_AFTER_MOVE_SECONDS]. The wait runs from [restartedAt] when
     * that is later: time the app spent frozen is not the host's silence.
     */
    fun moveWentUnanswered(
        movedAt: Double?,
        restartedAt: Double?,
        lastReplyAt: Double?,
        now: Double,
        floorSeconds: Double = ANSWER_AFTER_MOVE_SECONDS,
        beganAt: Double? = null,
        evidence: PathEvidence = PathEvidence(),
    ): Boolean {
        if (movedAt == null || (lastReplyAt ?: 0.0) >= (beganAt ?: movedAt)) return false
        val waited = now - max(movedAt, restartedAt ?: movedAt)
        val window = answerWindow(floorSeconds, evidence.roundTrip)
        if (waited < window) return false
        val delivering = evidence.transportQuietFor?.let { it < window } == true
        return !delivering || waited >= LONGEST_ANSWER_AFTER_MOVE_SECONDS
    }
}
