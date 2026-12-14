package pl.dmq.peering.feature.stage

import pl.dmq.peering.feature.remote.PictureState
import pl.dmq.peering.session.history.SessionRecord

/**
 * Turns the session's phase and picture into the reconnect stage the card shows, holding the one fact the phases do not:
 * that a redial is still going until its picture is back, though the session is already ready again.
 */
internal class ReconnectTracker {
    enum class Phase { READY, RECONNECTING, OTHER }

    data class Observed(val stage: ReconnectStage?, val reached: ReconnectChecklist.Reached)

    private var redialling = false
    private var attempt = 0
    private var overRelay: Boolean? = null

    fun observe(phase: Phase, path: SessionRecord.Path?, redialAttempt: Int, picture: PictureState): Observed {
        if (path != null) overRelay = path == SessionRecord.Path.RELAY
        return when (phase) {
            Phase.RECONNECTING -> {
                redialling = true
                attempt = redialAttempt
                Observed(redial(), ReconnectChecklist.Reached.NOTHING_YET)
            }
            Phase.READY -> when {
                redialling && picture != PictureState.LIVE -> Observed(redial(), ReconnectChecklist.Reached.READY)
                picture == PictureState.STALLED -> Observed(ReconnectStage.WaitingForMac, ReconnectChecklist.Reached.NOTHING_YET)
                else -> {
                    redialling = false
                    Observed(null, ReconnectChecklist.Reached.RECOVERED)
                }
            }
            Phase.OTHER -> {
                redialling = false
                Observed(null, ReconnectChecklist.Reached.NOTHING_YET)
            }
        }
    }

    private fun redial() = ReconnectStage.Redialling(attempt, overRelay)
}
