package pl.dmq.peering.session.controller

import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator

/** Feeds what the live link and the reconnect ladder report into one [LinkRecoveryIndicator], so a stall and a redial read as a single reconnect. */
internal class SessionRecovery(private val clock: Clock) {
    private val indicator = LinkRecoveryIndicator()
    private var countedLink: ConnectedLink? = null
    private var deliveredBeforeThisLink = 0L
    private var deliveredOnThisLink = 0L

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
                framesDelivered = picturesDeliveredSoFar(live),
            ),
            now = clock.monotonicSeconds(),
        )
        return indicator.stage
    }

    /** Counted across links: a new link starts at zero, and a count that fell back would hold the card for the full picture wait. Null before any link. */
    private fun picturesDeliveredSoFar(live: ConnectedLink?): Long? {
        if (live != null && live !== countedLink) {
            deliveredBeforeThisLink += deliveredOnThisLink
            deliveredOnThisLink = 0
            countedLink = live
        }
        live?.let { deliveredOnThisLink = it.picturesDelivered }
        return if (countedLink == null) null else deliveredBeforeThisLink + deliveredOnThisLink
    }
}
