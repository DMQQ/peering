package pl.dmq.peering.session.controller

import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator

/** Feeds what the live link and the reconnect ladder report into one [LinkRecoveryIndicator], so a stall and a redial read as a single reconnect. */
internal class SessionRecovery(private val clock: Clock) {
    private val indicator = LinkRecoveryIndicator()

    /** The stage to show now, or null when the session is healthy or has ended. [live] is null between links. */
    fun refresh(phase: SessionPhase, live: ConnectedLink?, attempt: Int, overRelay: Boolean?): LinkRecoveryIndicator.Stage? {
        val ready = phase is SessionPhase.Ready && live != null
        indicator.update(
            LinkRecoveryIndicator.Signals(
                isReady = ready,
                isStalled = ready && live?.controlStalled() == true,
                isBeingPutBack = phase is SessionPhase.Reconnecting,
                canMoveToRelay = false,
                attempt = attempt,
                overRelay = overRelay,
                lastAnswerAt = live?.lastAnswerAtSeconds,
                framesDelivered = live?.picturesDelivered,
            ),
            now = clock.monotonicSeconds(),
        )
        return indicator.stage
    }
}
