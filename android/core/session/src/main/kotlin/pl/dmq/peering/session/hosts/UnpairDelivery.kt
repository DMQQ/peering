package pl.dmq.peering.session.hosts

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.DiscoveredHost

/**
 * Tells each forgotten host to unpair this phone, now or when it is next on this network. Never over the relay: that
 * spends the person's relay time on a host they no longer have. Call it on the scope's dispatcher.
 */
class UnpairDelivery(
    private val owed: OwedUnpairs,
    private val clock: Clock,
    private val scope: CoroutineScope,
    private val nearby: () -> List<DiscoveredHost>,
    private val inUse: () -> Set<String>,
    private val tell: suspend (host: DiscoveredHost, publicKey: ByteArray) -> Boolean,
) {
    private val underWay = mutableMapOf<String, Job>()
    private val lastAttempts = mutableMapOf<String, Double>()

    /** [farewell] tells the host over the session that was open with it; null when there was none. */
    fun owe(hostId: String, publicKey: ByteArray, farewell: (suspend () -> Boolean)?) {
        owed.owe(hostId, publicKey)
        if (farewell != null) start(hostId, farewell)
        deliver()
    }

    fun deliver() {
        val hosts = nearby()
        val now = clock.monotonicSeconds()
        for (hostId in owed.due(hosts.map { it.id }.toSet(), underWay.keys + inUse(), lastAttempts, now)) {
            val host = hosts.firstOrNull { it.id == hostId } ?: continue
            val key = owed.keyOf(hostId) ?: continue
            lastAttempts[hostId] = now
            start(hostId) { tell(host, key) }
        }
    }

    /** Before a dial to a host that was forgotten: told now, it would drop the pairing the person is about to make. The debt itself goes only once they have paired. */
    fun pause(hostId: String) {
        underWay.remove(hostId)?.cancel()
    }

    fun paired(hostId: String) = owed.clear(hostId)

    private fun start(hostId: String, telling: suspend () -> Boolean) {
        val job = scope.launch(start = CoroutineStart.LAZY) {
            val told = telling()
            underWay.remove(hostId)
            if (told) owed.clear(hostId) else deliver()
        }
        underWay[hostId] = job
        job.start()
    }
}
