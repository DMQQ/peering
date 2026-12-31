package pl.dmq.peering.session.controller

import pl.dmq.peering.session.connection.CarryOverPolicy
import pl.dmq.peering.session.connection.LivenessMonitor

/**
 * Whether the computer still answers once the app is back, asked twice: a session can look healthy with nothing under it,
 * and one late answer is a lost packet. Silence is met with a new connection, since a computer that dropped the session
 * while the app was away ignores its packets on every path. Times are monotonic seconds.
 */
internal class ReturnCheck(private val liveness: LivenessMonitor) {
    enum class Verdict { WAITING, ASK_AGAIN, UNANSWERED }

    private class Asked(val returnedAt: Double, val lastAskedAt: Double, val again: Boolean)

    @Volatile
    private var asked: Asked? = null

    /** The app returned and the computer was pinged. */
    fun begin(now: Double) {
        asked = Asked(returnedAt = now, lastAskedAt = now, again = false)
    }

    fun cancel() {
        asked = null
    }

    /** Ping the computer once more on [Verdict.ASK_AGAIN]. */
    fun judge(now: Double): Verdict {
        val current = asked ?: return Verdict.WAITING
        if ((liveness.lastPongAtSeconds ?: -1.0) >= current.returnedAt) {
            cancel()
            return Verdict.WAITING
        }
        if (now - current.lastAskedAt < CarryOverPolicy.answerAfterReturn(liveness.smoothedLatencyMillis())) return Verdict.WAITING
        if (current.again) return Verdict.UNANSWERED
        asked = Asked(current.returnedAt, lastAskedAt = now, again = true)
        return Verdict.ASK_AGAIN
    }
}
