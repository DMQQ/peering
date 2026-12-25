package pl.dmq.peering.background

import pl.dmq.peering.session.notices.KeepAlivePolicy
import pl.dmq.peering.session.notices.SessionCard
import pl.dmq.peering.session.notices.SessionCardInput
import pl.dmq.peering.session.notices.SessionCardTracker

/**
 * Puts the session card where it belongs: on the foreground service while there is a session to keep alive and the
 * setting asks for it, else as a plain notification.
 */
internal class SessionCardPublisher(
    private val keepAlive: KeepAliveHost,
    private val sink: NoticeSink,
    nowMillis: () -> Long,
) {
    private val tracker = SessionCardTracker(nowMillis)
    private var shown: Pair<SessionCard?, Boolean> = null to false
    private var serving = false
    private var refused = false

    fun update(input: SessionCardInput?, keepsSession: Boolean, away: Boolean) {
        // A refusal is retried once the app is on screen, where Android allows a start.
        if (refused && !away) {
            refused = false
            shown = null to false
        }
        val card = tracker.next(input, away)
        val serve = card != null && KeepAlivePolicy.statusFor(keepsSession, input?.phase) != null
        val wanted = card to serve
        if (wanted == shown) return
        shown = wanted
        if (serve && card != null) serve(card, away) else show(card, away)
    }

    private fun serve(card: SessionCard, away: Boolean) {
        sink.removeSession()
        serving = keepAlive.run(card)
        refused = !serving
        if (refused) sink.showSession(card, staleAfterMillis(card, away))
    }

    private fun show(card: SessionCard?, away: Boolean) {
        if (serving) keepAlive.stop()
        serving = false
        if (card == null) sink.removeSession() else sink.showSession(card, staleAfterMillis(card, away))
    }

    /** With nothing keeping the process alive, a connection attempt that stops being reported is not left on show. */
    private fun staleAfterMillis(card: SessionCard, away: Boolean): Long? = when (card.phase) {
        SessionCard.Phase.Pending, SessionCard.Phase.Reconnecting -> if (away) STALE_AWAY_MILLIS else STALE_MILLIS
        SessionCard.Phase.Active, SessionCard.Phase.Dropped, SessionCard.Phase.Paused -> null
    }

    private companion object {
        const val STALE_MILLIS = 45_000L
        const val STALE_AWAY_MILLIS = 30_000L
    }
}
