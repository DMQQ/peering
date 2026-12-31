package pl.dmq.peering.session.hosts

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

/**
 * The paired computer the person opened while nothing could reach it: which one is being looked for, and when the looking
 * stops. [nearby] is every computer listed on this network; the one waited for is given to [dial] as soon as it is there.
 */
class HostWaiting(private val scope: CoroutineScope, private val nearby: Flow<Collection<String>>, private val dial: (hostId: String) -> Unit) {
    enum class Status {
        /** Dialled the moment the computer is listed. */
        LOOKING,

        /** The wait ran its length. Nothing is dialled until the person asks again. */
        NOT_FOUND,
    }

    data class Wait(val hostId: String, val status: Status)

    private val current = MutableStateFlow<Wait?>(null)
    private var watch: Job? = null

    val wait: StateFlow<Wait?> = current.asStateFlow()

    fun begin(hostId: String) {
        watch?.cancel()
        current.value = Wait(hostId, Status.LOOKING)
        watch = scope.launch {
            val listed = withTimeoutOrNull(PATIENCE) { listed(hostId) } != null
            if (!listed) {
                current.value = Wait(hostId, Status.NOT_FOUND)
                listed(hostId)
            }
            current.value = null
            if (listed) dial(hostId)
        }
    }

    /** The person stopped the wait or read its ending, or a dial took over. */
    fun stop() {
        watch?.cancel()
        current.value = null
    }

    fun forget(hostId: String) {
        if (current.value?.hostId == hostId) stop()
    }

    private suspend fun listed(hostId: String) = nearby.first { hostId in it }

    private companion object {
        /** Long enough for a computer that was just woken to announce itself, short enough that the person is still there to read the answer. */
        val PATIENCE: Duration = 20.seconds
    }
}
