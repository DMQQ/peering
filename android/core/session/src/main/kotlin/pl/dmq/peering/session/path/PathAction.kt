package pl.dmq.peering.session.path

import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.DirectPathState

/** What [DirectPathPolicy] wants done. */
sealed interface PathAction {
    data object AskRelay : PathAction

    /** A small question to an address; only one that answers is worth asking quiche to validate. */
    data class Echo(val address: PeerAddress) : PathAction

    data class Probe(val address: PeerAddress) : PathAction

    data class Knock(val address: PeerAddress) : PathAction

    data class Migrate(val address: PeerAddress) : PathAction

    data object RefreshRelayBinding : PathAction

    data class Report(val state: DirectPathState) : PathAction

    /** The attempt has run its time without opening. */
    data object VerdictDue : PathAction

    data class OnPath(val kind: PathKind) : PathAction

    /** The relay's route to this phone is stale, so the owner asks for a new one. */
    data object RenewRelay : PathAction

    /** Time to see whether the phone's own addresses changed. */
    data object RecheckCandidates : PathAction
}
