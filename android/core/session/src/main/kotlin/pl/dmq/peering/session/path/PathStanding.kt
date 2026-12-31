package pl.dmq.peering.session.path

import pl.dmq.peering.session.ports.PeerAddress
import kotlin.math.min

/**
 * What a session's mover has learnt about each address of the computer, and whether one has earned a move onto it. A mover
 * that moved on the first answer took one connection through four paths in two seconds, each just gone silent or answered
 * once. Confined to the connection's thread, and handed from a mover to the one that replaces it. Times are monotonic seconds.
 */
class PathStanding {
    /** Why an address is not moved onto yet. */
    enum class Blocker {
        /** It went silent under this session and is resting. */
        RESTING,

        /** A silence has just moved the session, or this address has failed it before, and it has not kept answering since. */
        UNPROVEN,

        /** The connection moved onto a direct path a moment ago. */
        SETTLING,
        UNANSWERED,

        /** Its answers take clearly longer than the path in use. */
        SLOWER,
    }

    private class Rest(val times: Int, val until: Double) {
        /** Past this the address starts again with a clean record. */
        val forgivenAt = until + PROBATION
    }

    private val answers = mutableMapOf<PeerAddress, AnswerRecord>()
    private val rests = mutableMapOf<PeerAddress, Rest>()
    private var holdDownUntil: Double? = null
    private var upgradedAt: Double? = null

    fun asked(address: PeerAddress, now: Double) = answers.getOrPut(address, ::AnswerRecord).asked(now)

    fun answered(address: PeerAddress, roundTrip: Double?, now: Double) = answers.getOrPut(address, ::AnswerRecord).answered(roundTrip, now)

    /** The path in use went silent and the session fell back to the relay. [address] is that path when it is known. */
    fun wentSilent(address: PeerAddress?, now: Double) {
        holdDownUntil = now + HOLD_DOWN
        if (address == null) return
        val times = (onRecord(address, now)?.times ?: 0) + 1
        val rest = min(LONGEST_REST, FIRST_REST * (1 shl min(times - 1, LARGEST_DOUBLING)))
        rests[address] = Rest(times, until = now + rest)
        answers -= address
    }

    fun movedOntoDirectPath(now: Double) {
        upgradedAt = now
    }

    /** What [address] has answered no longer says anything: it failed validation. */
    fun forget(address: PeerAddress) {
        answers -= address
    }

    /**
     * Answers belong to the network they were heard on. Rests and the hold-down stay: several changes are reported in one walk
     * out of Wi-Fi range, which is when a path that just went silent answers once more.
     */
    fun networkChanged() {
        answers.clear()
        upgradedAt = null
    }

    /** Why [address] is not worth validating, or null when it is. [inUse] is the round trip of the path the connection is on. */
    fun blocker(address: PeerAddress, kind: PathKind, inUse: Double?, now: Double): Blocker? {
        restriction(address, kind, now)?.let { return it }
        val record = answers[address]?.takeIf { it.hasAnswered } ?: return Blocker.UNANSWERED
        val typical = record.typicalRoundTrip
        return Blocker.SLOWER.takeIf { inUse != null && typical != null && isClearlySlower(typical, inUse) }
    }

    /** What keeps the connection off [address] whatever it has answered, which also holds for a path quiche already validated. */
    fun restriction(address: PeerAddress, kind: PathKind, now: Double): Blocker? {
        val rest = onRecord(address, now)
        if (rest != null && now < rest.until) return Blocker.RESTING
        val heldDown = holdDownUntil?.let { now < it } == true
        if ((rest != null || heldDown) && answers[address]?.hasKeptAnswering(now) != true) return Blocker.UNPROVEN
        // Arriving on the LAN is the one move worth making at once.
        val settling = upgradedAt?.let { now - it < UPGRADE_SPACING } == true
        return Blocker.SETTLING.takeIf { settling && kind != PathKind.LAN }
    }

    private fun onRecord(address: PeerAddress, now: Double): Rest? = rests[address]?.takeIf { now < it.forgivenAt }

    companion object {
        /** After a silence moved the session to the relay, only an address that has proven itself is moved onto. */
        const val HOLD_DOWN = 10.0

        /** The rest of a path that went silent, doubled each time it does so again before it is forgiven. */
        const val FIRST_REST = 10.0
        const val LONGEST_REST = 240.0

        /** After its rest a path stays on record this long: it has to prove itself, and going silent again doubles its rest. */
        const val PROBATION = 120.0

        /** Between two moves onto better direct paths, so a session does not climb the ranks one path at a time. */
        const val UPGRADE_SPACING = 10.0
        private const val LARGEST_DOUBLING = 8

        /** An idle question against a path carrying a picture is not like for like, so only a clear gap counts. */
        internal fun isClearlySlower(candidate: Double, inUse: Double): Boolean = candidate > inUse * 1.5 + 0.05
    }
}
