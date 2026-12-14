package pl.dmq.peering.quic

import java.util.concurrent.ConcurrentLinkedQueue

/**
 * Decides whether this end's packets to the relay go over UDP or over the relay's TCP port, and carries them over TCP when UDP is
 * blocked. Everything but the carrier's callbacks runs on the link's thread. [wake] interrupts the link's wait when a packet
 * arrives on TCP.
 */
internal class RelayCarry(
    private val route: RelayRoute,
    private val sendUdp: (ByteArray) -> Unit,
    private val wake: () -> Unit,
    private val openCarrier: (address: java.net.InetSocketAddress, token: ByteArray, onPacket: (ByteArray) -> Unit, onFailed: () -> Unit) -> PacketCarrier =
        { address, token, onPacket, onFailed -> RelayStreamCarrier(address, token, onPacket, onFailed) },
) {
    private val arrived = ConcurrentLinkedQueue<ByteArray>()
    private var probe: RelayReachability? = null
    private var carrier: PacketCarrier? = null

    /** Whether packets for the relay go over TCP now. */
    val carrying: Boolean get() = carrier != null

    /** Starts (or restarts, after a move onto another network) the check of whether UDP reaches the relay. */
    fun probe(now: Double) {
        carrier?.close()
        carrier = null
        probe = if (route.stream != null) RelayReachability(now) else null
    }

    /** Sends the pings that are due and, with no answer by the deadline, moves to TCP. */
    fun tick(now: Double) {
        // A carrier the relay closed (an older relay refuses a video token on its TCP port) leaves UDP as the route.
        if (carrier?.isClosed == true) carrier = null
        val check = probe ?: return
        while (check.pingDue(now)) sendUdp(route.token + RelayStreamFrames.PING)
        when (check.verdict(now)) {
            RelayReachability.Verdict.Waiting -> Unit
            RelayReachability.Verdict.Udp -> probe = null
            RelayReachability.Verdict.CarryOverTcp -> {
                probe = null
                carryOverTcp()
            }
        }
    }

    /** Whether the check still needs the link to wake by itself. */
    fun needsTimer(now: Double): Boolean = probe?.pending(now) == true

    /** A datagram came from the relay. True when it was the relay's own answer and is not for the connection. */
    fun consumes(packet: ByteArray, length: Int): Boolean {
        if (length == RelayStreamFrames.PONG.size && packet.copyOf(length).contentEquals(RelayStreamFrames.PONG)) {
            probe?.answered()
            return true
        }
        probe?.heardFromRelay()
        return false
    }

    /** Packets that came over TCP since the last call. */
    fun takeArrived(handler: (ByteArray) -> Unit) {
        while (true) handler(arrived.poll() ?: return)
    }

    fun send(packet: ByteArray) {
        carrier?.send(packet)
    }

    fun close() {
        carrier?.close()
        carrier = null
    }

    private fun carryOverTcp() {
        val stream = route.stream ?: return
        val made = openCarrier(
            stream,
            route.token,
            { packet ->
                // An empty frame is the relay's keepalive, not a packet for the connection.
                if (packet.isNotEmpty()) arrived += packet
                wake()
            },
            { wake() },
        )
        carrier = made
        made.send(ByteArray(0))
    }
}
