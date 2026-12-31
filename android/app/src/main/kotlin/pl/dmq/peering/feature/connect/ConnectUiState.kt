package pl.dmq.peering.feature.connect

import pl.dmq.peering.feature.pairing.HostIdEntryState
import pl.dmq.peering.session.relay.RelayAnswers

data class ConnectUiState(
    val listing: HostListing = HostListing.EMPTY,
    val nearbyPhase: NearbyPhase = NearbyPhase.Searching,
    /** The trusted host the user has asked to forget, awaiting confirmation. */
    val forgetTarget: HostRow? = null,
    val message: ConnectMessage? = null,
    val entry: HostIdEntryState = HostIdEntryState(),
    /** False until the stored hosts have been read: an empty list before that is not a first run. */
    val loaded: Boolean = false,
    /** True while any session is open, connecting included. */
    val sessionOpen: Boolean = false,
    val relay: RelayAnswers = RelayAnswers(),
) {
    /** True when the first thing to do is to install Peering on a computer. One found nearby already runs it. */
    val needsFirstComputer: Boolean get() = loaded && listing.paired.isEmpty() && listing.nearby.isEmpty()

    /** True while a computer is connecting or connected: pairing opens a connection of its own, so the open one has to end first. */
    val isBusy: Boolean get() = sessionOpen || (listing.paired + listing.nearby).any { it.status == HostStatus.Connected }
}

/** A note under the Connect header. [isFailure] says whether it reports something that went wrong or something that was done. */
sealed interface ConnectMessage {
    val isFailure: Boolean get() = true

    data object ForgetFailed : ConnectMessage

    data object WakeNoAddress : ConnectMessage

    /** Addresses were on file but none could be read, so no packet went out. */
    data object WakeUnreadable : ConnectMessage

    data class WakeSent(val count: Int) : ConnectMessage {
        override val isFailure: Boolean get() = false
    }
}
