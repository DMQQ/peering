package pl.dmq.peering.quic

/**
 * Whether UDP reaches the relay: three pings, then a decision. The caller sends a ping each time [pingDue] says so, reports what it
 * hears, and asks [verdict] on its timer. Times are monotonic seconds. Mirrors the Rust crate's `ReachabilityProbe`.
 */
internal class RelayReachability(private val startedAt: Double) {
    enum class Verdict { Waiting, Udp, CarryOverTcp }

    private var pingsSent = 0
    private var answered = false
    private var heardAnything = false

    /** True once for each ping that has come due and not been sent. */
    fun pingDue(now: Double): Boolean {
        if (answered || pingsSent >= PING_AT.size || now - startedAt < PING_AT[pingsSent]) return false
        pingsSent += 1
        return true
    }

    fun answered() {
        answered = true
    }

    /** A relay too old to answer a ping still forwards the Mac's packets, and those show UDP works. */
    fun heardFromRelay() {
        heardAnything = true
    }

    fun verdict(now: Double): Verdict = when {
        answered || heardAnything -> Verdict.Udp
        now - startedAt >= DECIDE_AT -> Verdict.CarryOverTcp
        else -> Verdict.Waiting
    }

    /** Whether the check still has something to do at a later time. */
    fun pending(now: Double): Boolean = verdict(now) == Verdict.Waiting

    private companion object {
        val PING_AT = doubleArrayOf(0.0, 0.4, 0.8)
        const val DECIDE_AT = 1.5
    }
}
