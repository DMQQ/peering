package pl.dmq.peering.session.ports

/** How a relayed connection that can move between paths is driven. Every method is safe from any thread. */
interface DirectPaths {
    /** The port the connection's socket is bound to now, which the phone's announced addresses carry. */
    val localPort: Int

    /** Runs [driver] on the connection's thread against its sockets, replacing the one before. */
    fun drive(driver: PathDriver)

    /** Runs [work] on the connection's thread, before the driver's next turn. */
    fun post(work: () -> Unit)

    /** Sends from a socket on the phone's new network from now on. False when none can be opened. */
    fun openNewSocket(): Boolean

    /**
     * Packets for the relay go to [relay] with [token] from now on, and the relay is told at once where the phone is.
     * [stream] is where they go over TCP if UDP to the relay is blocked.
     */
    fun useRelay(relay: PeerAddress, token: ByteArray, stream: PeerAddress?)
}
