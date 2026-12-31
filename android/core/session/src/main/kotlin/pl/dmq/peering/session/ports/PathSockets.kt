package pl.dmq.peering.session.ports

/** [roundTripSeconds] is zero while unmeasured. */
class PathInUse(val peer: PeerAddress, val roundTripSeconds: Double)

class EchoReply(val address: PeerAddress, val roundTripSeconds: Double)

/** What a [PathDriver] can do with the connection and its socket. Valid only during the call that hands it over. */
interface PathSockets {
    /** The relay's resolved address, or null for a connection that does not go through one. */
    val relay: PeerAddress?

    /** Seconds since a packet of the connection last arrived, from anywhere; null before the first. */
    val silence: Double?

    /** What the connection measures on the path it is on; null before it has one. */
    val pathInUse: PathInUse?

    /** How many unused connection ids the computer has given, one for each new path. */
    val spareIds: Int

    /** Sends the echo question to [address]. */
    fun echo(address: PeerAddress)

    /** The answers to [echo] since the last call. */
    fun takeEchoReplies(): List<EchoReply>

    /** One byte that no QUIC stack reads, which opens the phone's NAT toward [address]. */
    fun knock(address: PeerAddress)

    fun isValidated(address: PeerAddress): Boolean

    /** Starts validating a path to [address]. False when quiche refuses, as with no spare id. */
    fun probe(address: PeerAddress): Boolean

    /** Moves sending to the path to [address]. */
    fun migrate(address: PeerAddress): Boolean

    fun refreshRelayBinding()
}
