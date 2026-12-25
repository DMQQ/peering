package pl.dmq.peering.session.relay

import pl.dmq.peering.session.ports.PeerAddress

/** Where the direct path attempt has got. [Open] means [PeerAddress] authenticated. */
sealed interface DirectPathState {
    data object NotTried : DirectPathState

    data class Probing(val peer: PeerAddress) : DirectPathState

    data class Open(val peer: PeerAddress) : DirectPathState

    data object NoAddress : DirectPathState

    data class AddressUnusable(val peer: PeerAddress) : DirectPathState

    /** The time was up. A null [peer] means the relay never said where the computer is. */
    data class GaveUp(val peer: PeerAddress?) : DirectPathState

    /** What an attempt still in progress comes to when its time is up. */
    fun verdict(): DirectPathState = when (this) {
        NoAddress -> GaveUp(null)
        is Probing -> GaveUp(peer)
        else -> this
    }

    /** The state after [outcome], or null when it is not news: an open or given up path is not taken back by a later look-up. */
    fun updated(outcome: DirectPathState): DirectPathState? = when {
        (this is Open || this is GaveUp) && outcome is Probing -> null
        else -> outcome.takeIf { it != this }
    }
}
