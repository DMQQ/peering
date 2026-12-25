package pl.dmq.peering.session.path

import pl.dmq.peering.session.relay.DirectPathState

/** What a [DirectPathMover] tells its owner, on the connection's thread. */
sealed interface PathUpdate {
    /** The owner asks the relay where the computer is and answers with [DirectPathMover.peerAddressAnswered]. */
    data object AskRelay : PathUpdate

    data class Report(val state: DirectPathState) : PathUpdate

    data object VerdictDue : PathUpdate

    data class OnPath(val kind: PathKind) : PathUpdate

    data object RenewRelay : PathUpdate

    data object RecheckCandidates : PathUpdate

    data class ProbeRefused(val spareIds: Int) : PathUpdate
}
