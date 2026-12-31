package pl.dmq.peering.session.ports

import kotlinx.coroutines.flow.Flow

/** Seconds since any packet arrived and the measured round trip, each null before the first. */
class PathReading(val quietForSeconds: Double?, val roundTripSeconds: Double?)

/** The TLS byte stream carrying the control connection. Frames are cut by the caller, not by the transport. */
interface ControlTransport {
    /** Writes [bytes] to the connection. Throws when the connection is gone. */
    suspend fun send(bytes: ByteArray)

    /** Chunks read from the connection in arrival order. Completes when the connection ends. */
    val received: Flow<ByteArray>

    /**
     * What the last frame said about the host. A transport that cuts frames itself caps them at 64 KiB and hands over one at a
     * time until one [provesHost]; for the rest the caller, who cuts them, does.
     */
    fun frameJudged(provesHost: Boolean) {}

    /** Ends the connection. Calling it again does nothing. */
    fun close()

    /**
     * Whether this is a QUIC connection: the picture and sound arrive on it, already put back together, the paths are moved by
     * the transport itself, and no second connection or relay lane is wanted beside it.
     */
    val isQuic: Boolean get() = false

    /**
     * The phone's network changed. A connection that can move itself onto the new one does, keeping the session, and says so;
     * the rest return false and are left to the usual reconnect.
     */
    fun followNetwork(): Boolean = false

    /** Whether [onPathValidated] will be called after a move; a transport that cannot tell leaves the caller to judge the move by time alone. */
    val reportsPathValidation: Boolean get() = false

    /** Calls [listener] from the transport's thread each time the path a [followNetwork] moved onto is validated: the new route carries traffic both ways. */
    fun onPathValidated(listener: () -> Unit) {}

    /** Puts a packet the peer must acknowledge on the wire, which its code never sees. Only a QUIC connection can. */
    fun keepAlive() {}

    /** What the connection measures of the path it is on; null for one that counts no packets. */
    val pathReading: PathReading? get() = null

    /** Moving between the relay and a straight path; null for a connection that cannot. */
    val directPaths: DirectPaths? get() = null

    /** The 65-byte P-256 point from the certificate the peer presented, or null before the TLS handshake finished. */
    fun peerPublicKey(): ByteArray?
}
