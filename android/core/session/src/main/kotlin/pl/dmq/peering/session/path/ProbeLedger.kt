package pl.dmq.peering.session.path

import pl.dmq.peering.session.ports.PeerAddress

/** What became of validating each address: under way, failed or refused. */
internal class ProbeLedger {
    private val probing = mutableSetOf<PeerAddress>()
    private val failedAt = mutableMapOf<PeerAddress, Double>()
    private val refusedAt = mutableMapOf<PeerAddress, Double>()

    // Trap: probing a dead address again every few seconds wedged the connection's sender for ~15 s at a time.
    fun failedRecently(address: PeerAddress, now: Double): Boolean = failedAt[address]?.let { now - it < COOLDOWN_AFTER_FAILURE } == true

    /** Neither being validated nor refused a moment ago. */
    fun isFree(address: PeerAddress, now: Double): Boolean =
        address !in probing && refusedAt[address]?.let { now - it < RETRY_AFTER_REFUSAL } != true

    fun started(address: PeerAddress) {
        probing += address
    }

    fun refused(address: PeerAddress, now: Double) {
        probing -= address
        refusedAt[address] = now
    }

    fun failed(address: PeerAddress, now: Double) {
        probing -= address
        failedAt[address] = now
    }

    fun settled(address: PeerAddress) {
        probing -= address
    }

    fun clear() {
        probing.clear()
        failedAt.clear()
        refusedAt.clear()
    }

    private companion object {
        const val COOLDOWN_AFTER_FAILURE = 60.0
        const val RETRY_AFTER_REFUSAL = 1.0
    }
}
