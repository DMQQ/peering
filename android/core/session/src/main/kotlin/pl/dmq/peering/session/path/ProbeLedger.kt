package pl.dmq.peering.session.path

import pl.dmq.peering.session.ports.PeerAddress

/** What is known about each address: whether it answered the echo, is being validated, failed or was refused. */
internal class ProbeLedger {
    private val echoed = mutableSetOf<PeerAddress>()
    private val probing = mutableSetOf<PeerAddress>()
    private val failedAt = mutableMapOf<PeerAddress, Double>()
    private val refusedAt = mutableMapOf<PeerAddress, Double>()

    // Trap: probing a dead address again every few seconds wedged the connection's sender for ~15 s at a time.
    fun failedRecently(address: PeerAddress, now: Double): Boolean = failedAt[address]?.let { now - it < COOLDOWN_AFTER_FAILURE } == true

    private fun refusedRecently(address: PeerAddress, now: Double): Boolean = refusedAt[address]?.let { now - it < RETRY_AFTER_REFUSAL } == true

    /** Only an address that answered the echo is probed: a silent one would stall the live path. */
    fun next(targets: List<PeerAddress>, now: Double): List<PathAction> =
        targets.filter { it !in probing && !refusedRecently(it, now) }.map { address ->
            if (address in echoed) {
                probing += address
                PathAction.Probe(address)
            } else {
                PathAction.Echo(address)
            }
        }

    fun answered(address: PeerAddress, now: Double, wanted: Boolean): List<PathAction> {
        echoed += address
        if (!wanted || failedRecently(address, now) || refusedRecently(address, now) || !probing.add(address)) return emptyList()
        return listOf(PathAction.Probe(address))
    }

    fun refused(address: PeerAddress, now: Double) {
        probing -= address
        refusedAt[address] = now
    }

    fun failed(address: PeerAddress, now: Double) {
        failedAt[address] = now
        forget(address)
    }

    fun settled(address: PeerAddress) {
        probing -= address
    }

    fun forget(address: PeerAddress) {
        probing -= address
        echoed -= address
    }

    fun clear() {
        echoed.clear()
        probing.clear()
        failedAt.clear()
        refusedAt.clear()
    }

    private companion object {
        const val COOLDOWN_AFTER_FAILURE = 60.0
        const val RETRY_AFTER_REFUSAL = 1.0
    }
}
