package pl.dmq.peering.session.notices

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import pl.dmq.peering.session.history.SessionRecord

/** What the session notification shows, the Android counterpart of the iOS session card. */
@Serializable
data class SessionCard(
    val phase: Phase,
    val hostId: String?,
    val hostName: String?,
    /** How the session is carried; null until the handshake has decided. */
    val path: SessionRecord.Path? = null,
    /** Unix milliseconds; null until the session is up, since a running clock before that would be untrue. */
    val startedAtMillis: Long? = null,
    val sessionCount: Int = 1,
    val work: List<Work> = emptyList(),
) {
    enum class Phase {
        Pending,
        Active,
        Reconnecting,
        Dropped,

        /** Lost while the app was in the background: the computer is fine, so it must not alarm. */
        Paused,
    }

    enum class WorkState { Live, Waiting, Failed }

    @Serializable
    data class Work(val name: String, val state: WorkState, val detail: String? = null)

    /** A session that was lost offers the way back in; the others the way out. */
    val isLost: Boolean get() = phase == Phase.Dropped || phase == Phase.Paused

    fun encoded(): String = json.encodeToString(serializer(), this)

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun decoded(text: String?): SessionCard? =
            text?.let { runCatching { json.decodeFromString(serializer(), it) }.getOrNull() }
    }
}
