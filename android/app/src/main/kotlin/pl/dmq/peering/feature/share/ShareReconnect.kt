package pl.dmq.peering.feature.share

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import pl.dmq.peering.session.history.SessionRecord

/** Which computer a share with no session open goes to first. */
internal object LastComputer {
    /**
     * The computer of the session the phone still holds, else the one most recently used, so long as it is still paired.
     * A computer that was unpaired since has nothing to dial.
     */
    fun of(held: String?, records: List<SessionRecord>, paired: Set<String>): String? =
        held?.takeIf { it in paired } ?: records.filter { it.hostId in paired }.maxByOrNull { it.startedAt }?.hostId
}

/**
 * Connecting to the last used computer for a share that arrived with no session open. It keeps which computer is being
 * dialled so the banner can say so and offer Cancel; what the dial achieved is read from the session itself.
 */
internal class ShareReconnect {
    private val dialling = MutableStateFlow<String?>(null)

    val hostId: StateFlow<String?> = dialling.asStateFlow()

    /** Dials [hostId] through [dial] and returns true, unless a session is already open or there is no computer to dial. */
    fun begin(hostId: String?, sessionOpen: Boolean, dial: (String) -> Unit): Boolean {
        if (sessionOpen || hostId == null) return false
        dialling.value = hostId
        dial(hostId)
        return true
    }

    /** Stops the attempt the share started; the shared files stay waiting. */
    fun cancel(endSession: () -> Unit) {
        if (dialling.value == null) return
        dialling.value = null
        endSession()
    }

    /** The share is over, sent or dropped, so a later session failure is nothing to do with it. */
    fun finish() {
        dialling.value = null
    }
}
