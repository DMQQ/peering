package pl.dmq.peering.feature.stage

import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage
import pl.dmq.peering.session.recovery.ReconnectChecklist.Reached

/** How far the reconnect card's steps have got, from the session's phase and the recovery stage the core publishes. */
internal object ReconnectProgress {
    /** A redial whose session is ready again is past its handshake and waits only for the picture; the core clears the stage once the picture is back. */
    fun reached(stage: Stage?, sessionReady: Boolean, handshaking: Boolean = false): Reached = when {
        stage is Stage.Redialling && sessionReady -> Reached.Ready
        stage is Stage.Redialling && handshaking -> Reached.Handshake
        else -> Reached.NothingYet
    }
}
