package pl.dmq.peering.feature.stage

import pl.dmq.peering.session.recovery.ReconnectChecklist.Reached

/** What the reconnect card says under its title, and where its mark stands. */
internal object ReconnectDetail {
    enum class Kind { COUNTDOWN, FAILURE, STAGE }

    /** Below this the next redial is as good as a Retry, so none is offered. */
    private const val RETRY_WORTH_OFFERING_SECONDS = 2.0

    fun kind(waitSeconds: Double, hasFailure: Boolean): Kind = when {
        waitSeconds >= RETRY_WORTH_OFFERING_SECONDS -> Kind.COUNTDOWN
        hasFailure -> Kind.FAILURE
        else -> Kind.STAGE
    }

    fun markStage(reached: Reached): Int = when (reached) {
        Reached.NothingYet -> 0
        Reached.Handshake -> 1
        Reached.Ready, Reached.Recovered -> 2
    }
}
