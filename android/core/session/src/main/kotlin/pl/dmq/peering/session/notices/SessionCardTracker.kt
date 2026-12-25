package pl.dmq.peering.session.notices

import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.history.SessionRecord

/** The session on screen as the card sees it. [sessionCount] is how many computers are open. */
data class SessionCardInput(
    val phase: SessionPhase,
    val hostId: String?,
    val hostName: String?,
    val sessionCount: Int,
    val work: List<SessionCard.Work>,
)

/**
 * Turns the session's phases into the card. A null input is a deliberate disconnect and the only thing that takes a
 * card down: a session that failed or was ended from the other side stays, paused when the app was in the background,
 * else dropped.
 */
class SessionCardTracker(private val nowMillis: () -> Long) {
    private var card: SessionCard? = null

    fun next(input: SessionCardInput?, away: Boolean): SessionCard? {
        val next = input?.let { move(it, away) }
        card = next
        return next
    }

    private fun move(input: SessionCardInput, away: Boolean): SessionCard? {
        val previous = card?.takeIf { it.hostId == input.hostId }
        val phase = input.phase
        val shown = when (phase) {
            is SessionPhase.Connecting, is SessionPhase.EnteringPairingCode -> SessionCard.Phase.Pending
            is SessionPhase.Ready -> SessionCard.Phase.Active
            is SessionPhase.Reconnecting -> SessionCard.Phase.Reconnecting
            is SessionPhase.Failed, SessionPhase.Ended ->
                previous?.takeIf { it.isLost }?.phase ?: if (away) SessionCard.Phase.Paused else SessionCard.Phase.Dropped
            SessionPhase.Idle -> return null
        }
        val path: SessionRecord.Path? = (phase as? SessionPhase.Ready)?.path ?: previous?.path
        val startedAt = previous?.startedAtMillis ?: nowMillis().takeIf { shown == SessionCard.Phase.Active }
        return SessionCard(shown, input.hostId, input.hostName ?: previous?.hostName, path, startedAt, input.sessionCount, input.work)
    }
}
