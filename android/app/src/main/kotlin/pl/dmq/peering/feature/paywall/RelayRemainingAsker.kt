package pl.dmq.peering.feature.paywall

import kotlinx.coroutines.CancellationException
import pl.dmq.peering.session.relay.RelayRemainingAskPolicy

/**
 * Asks the relay how much time is left, when the app comes to the front and when a relayed session ends, so the figure
 * is the relay's and not a guess. [policy] decides whether a given moment is worth an ask.
 */
class RelayRemainingAsker(
    private val isMetered: () -> Boolean,
    private val pairedHosts: () -> List<String>,
    private val lastConnectedAtSeconds: () -> Map<String, Double>,
    private val relayedSessionLive: () -> Boolean,
    private val nowSeconds: () -> Double,
    private val ask: suspend (hostId: String) -> Long?,
    private val onRemaining: (Long) -> Unit,
    private val onFailure: (Exception) -> Unit = {},
) {
    private var lastAskedAt: Double? = null

    suspend fun askIfDue() {
        val now = nowSeconds()
        val hostId = RelayRemainingAskPolicy.hostToAsk(pairedHosts(), lastConnectedAtSeconds())
        val due = RelayRemainingAskPolicy.shouldAsk(
            isMetered = isMetered(),
            hasIdentity = true,
            hostId = hostId,
            relayedSessionLive = relayedSessionLive(),
            lastAskedAtSeconds = lastAskedAt,
            nowSeconds = now,
        )
        if (!due || hostId == null) return
        lastAskedAt = now
        try {
            ask(hostId)?.let(onRemaining)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            onFailure(failure)
        }
    }
}
