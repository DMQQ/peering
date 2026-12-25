package pl.dmq.peering.session.path

import pl.dmq.peering.session.ports.PeerAddress

/** The computer's announced addresses worth trying: a handful, so a list from the peer cannot turn this phone into a scanner. */
internal object AnnouncedCandidates {
    const val LIMIT = 8

    fun of(addresses: List<PeerAddress>, onTailnet: Boolean): List<Candidate> {
        var forwardSeen = false
        return addresses.mapNotNull { Candidate.announced(it, onTailnet) }.filter { candidate ->
            if (candidate.kind != PathKind.FORWARD) return@filter true
            // One only, the router's forward: any more would let a peer aim this phone's echoes at strangers.
            val first = !forwardSeen
            forwardSeen = true
            first
        }.take(LIMIT)
    }
}
