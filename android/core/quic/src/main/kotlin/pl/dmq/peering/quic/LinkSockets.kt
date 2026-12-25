package pl.dmq.peering.quic

import java.io.IOException
import java.net.InetSocketAddress
import java.nio.ByteBuffer
import java.nio.channels.DatagramChannel
import java.nio.channels.SelectionKey
import java.nio.channels.Selector
import pl.dmq.peering.session.ports.PeerAddress

/**
 * The sockets of one [QuicLink] and the relay route its packets take. Only the link's thread touches it, apart from
 * [wake].
 */
internal class LinkSockets(first: DatagramChannel, relay: RelayRoute?, private val selector: Selector) {
    private val channels = mutableListOf(first)
    var sending: DatagramChannel = first
        private set
    var relay: RelayRoute? = relay
        private set
    var carry: RelayCarry? = relay?.let(::carrierFor)
        private set

    fun registerFirst() = register(sending)

    fun wake() {
        runCatching { selector.wakeup() }
    }

    fun add(channel: DatagramChannel) {
        register(channel)
        channels += channel
    }

    /** New packets leave from [channel], one already added. */
    fun sendFrom(channel: DatagramChannel) {
        sending = channel
    }

    fun drop(channel: DatagramChannel) {
        channels -= channel
        channel.close()
    }

    /** Adopts another relay route and tells the relay where the phone is. */
    fun useRelay(address: PeerAddress, token: ByteArray, stream: PeerAddress?, nowSeconds: Double) {
        val route = RelayRoute(
            InetSocketAddress(address.host, address.port),
            token,
            stream?.let { InetSocketAddress(it.host, it.port) },
        )
        carry?.close()
        relay = route
        carry = carrierFor(route)
        bindRelay()
        carry?.probe(nowSeconds)
    }

    /** The token alone tells the relay where this end is. */
    fun bindRelay() {
        val route = relay ?: return
        val carrier = carry?.takeIf { it.carrying }
        if (carrier != null) carrier.send(ByteArray(0)) else send(route.token, route.address)
    }

    /** Sends a packet of the connection where quiche addressed it, with the relay's token in front on the way there. */
    fun sendPacket(packet: ByteArray, destination: String, otherwise: InetSocketAddress) {
        val to = parse(destination) ?: otherwise
        val route = relay
        when {
            route == null || to != route.address -> send(packet, to)
            carry?.carrying == true -> carry?.send(packet)
            else -> send(route.token + packet, route.address)
        }
    }

    /** A datagram the socket will not take now is dropped, as the network might: QUIC resends what matters. */
    fun send(bytes: ByteArray, to: InetSocketAddress) {
        try {
            sending.send(ByteBuffer.wrap(bytes), to)
        } catch (_: IOException) {
        }
    }

    /** Every datagram waiting on a selected socket, as sender, the local address it came in on, and length in [buffer]. */
    fun readAll(buffer: ByteArray, onPacket: (from: InetSocketAddress, local: String, length: Int) -> Unit) {
        val keys = selector.selectedKeys()
        for (key in keys) {
            val channel = key.attachment() as? DatagramChannel ?: continue
            val local = channel.localText()
            while (true) {
                val wrapped = ByteBuffer.wrap(buffer)
                val received = try {
                    channel.receive(wrapped)
                } catch (_: IOException) {
                    null
                }
                val from = received as? InetSocketAddress ?: break
                if (from == relay?.address && carry?.consumes(buffer, wrapped.position()) == true) continue
                onPacket(from, local, wrapped.position())
            }
        }
        keys.clear()
    }

    fun close() {
        carry?.close()
        channels.forEach { runCatching { it.close() } }
        runCatching { selector.close() }
    }

    private fun carrierFor(route: RelayRoute) = RelayCarry(route, sendUdp = { send(it, route.address) }, wake = ::wake)

    private fun register(channel: DatagramChannel) {
        channel.configureBlocking(false)
        channel.register(selector, SelectionKey.OP_READ, channel)
    }
}
