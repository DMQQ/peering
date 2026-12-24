package pl.dmq.peering.session.agent.guard

import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.wire.AgentRequest
import pl.dmq.peering.wire.AgentSpendingCap
import pl.dmq.peering.wire.AgentUsage

/**
 * Working while away from the computer: the caps and alert preference it is told, and the five-hour warnings. The
 * computer keeps neither caps nor, for a phone it has not met, the preference, so both go out after every listing.
 */
class AgentGuard(
    store: KeyValueStore,
    private val decisionsOnly: () -> Boolean,
    private val send: (AgentRequest) -> Unit,
) {
    private val stored = AgentGuardStore(store)
    private var hostID = ""

    private val mutableCaps = MutableStateFlow<Map<String, AgentSpendingCap>>(emptyMap())
    private val mutableDismissed = MutableStateFlow(stored.dismissedWarnings)
    private val mutableWarnings = MutableSharedFlow<AgentLimitWarning>(extraBufferCapacity = 4, onBufferOverflow = BufferOverflow.DROP_OLDEST)

    val caps: StateFlow<Map<String, AgentSpendingCap>> = mutableCaps.asStateFlow()
    val dismissedWarnings: StateFlow<Set<String>> = mutableDismissed.asStateFlow()

    /** Each warning once, as it is first reached. */
    val warnings: SharedFlow<AgentLimitWarning> = mutableWarnings.asSharedFlow()

    fun attach(hostID: String) {
        this.hostID = hostID
        mutableCaps.value = stored.caps(hostID)
    }

    fun onListing(sessionIDs: Set<String>) {
        stored.keepCaps(hostID, sessionIDs)
        mutableCaps.value = stored.caps(hostID)
        sendAlertPreference()
        mutableCaps.value.forEach { (id, cap) -> send(AgentRequest.SetSpendingCap(id, cap)) }
    }

    fun sendAlertPreference() = send(AgentRequest.SetAlertPreference(decisionsOnly()))

    fun setCap(sessionID: String, cap: AgentSpendingCap?) {
        stored.setCap(hostID, sessionID, cap)
        mutableCaps.value = stored.caps(hostID)
        send(AgentRequest.spendingCap(sessionID, cap))
    }

    fun onUsage(usage: AgentUsage) {
        val warning = AgentLimitWarning.current(usage.limits) ?: return
        if (warning.key in stored.givenWarnings) return
        stored.recordGiven(warning.key)
        mutableWarnings.tryEmit(warning)
    }

    fun dismiss(warningKey: String) {
        stored.dismiss(warningKey)
        mutableDismissed.value = stored.dismissedWarnings
    }
}
