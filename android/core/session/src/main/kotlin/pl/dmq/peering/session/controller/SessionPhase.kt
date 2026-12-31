package pl.dmq.peering.session.controller

import pl.dmq.peering.session.connection.HostCapability
import pl.dmq.peering.session.history.SessionRecord

/** Where the session stands from the user's side. */
sealed interface SessionPhase {
    data object Idle : SessionPhase

    data class Connecting(val path: SessionRecord.Path) : SessionPhase

    /** The Mac is showing six digits and the phone waits for the user to type them. [attempts] counts the wrong tries so far. */
    data class EnteringPairingCode(val attempts: Int, val error: PairingCodeError? = null) : SessionPhase

    data class Ready(
        val hostName: String,
        val capabilities: Set<HostCapability>,
        val path: SessionRecord.Path,
        /** The computer's hardware addresses from its hello, for waking it later. */
        val macAddresses: List<String> = emptyList(),
        /** The computer's own id from its hello, the only one known after connecting by typed address. */
        val hostId: String? = null,
        /** The product the computer says it is; null from an older host. */
        val model: String? = null,
        val isWindows: Boolean = false,
    ) : SessionPhase

    data class Reconnecting(val attempt: Int) : SessionPhase

    data class Failed(val reason: SessionFailure, val canRetry: Boolean) : SessionPhase

    data object Ended : SessionPhase
}
