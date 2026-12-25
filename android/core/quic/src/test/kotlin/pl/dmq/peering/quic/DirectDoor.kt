package pl.dmq.peering.quic

import java.net.InetSocketAddress
import java.net.SocketAddress
import java.nio.ByteBuffer
import pl.dmq.peering.session.path.DirectProbe

/**
 * A second way to the host beside the relay, as a LAN or punched address is: it answers the echo as the Mac's listener does
 * and carries everything else both ways. [shut] drops it all, as a path that went away does.
 */
class DirectDoor(private val host: InetSocketAddress) : AutoCloseable {
    private val front = loopbackChannel()
    private val back = loopbackChannel()
    val address: InetSocketAddress = front.address

    @Volatile private var phone: SocketAddress? = null
    @Volatile var shut = false

    /** Packets of the phone's carried on to the host. */
    @Volatile var carried = 0
        private set

    private val inbound = pump {
        val buffer = ByteBuffer.allocate(4096)
        val from = front.receive(buffer) ?: return@pump
        if (shut) return@pump
        buffer.flip()
        val packet = ByteArray(buffer.remaining()).also(buffer::get)
        val answer = DirectProbe.reply(packet)
        if (answer != null) {
            front.send(ByteBuffer.wrap(answer), from)
        } else if (packet.size > 1) {
            phone = from
            carried += 1
            back.send(ByteBuffer.wrap(packet), host)
        }
    }

    private val outbound = pump {
        val buffer = ByteBuffer.allocate(4096)
        back.receive(buffer) ?: return@pump
        val to = phone ?: return@pump
        if (!shut) front.send(buffer.flip() as ByteBuffer, to)
    }

    private fun pump(step: () -> Unit) = Thread {
        try {
            while (true) step()
        } catch (_: java.nio.channels.ClosedChannelException) {
        }
    }.apply {
        isDaemon = true
        start()
    }

    override fun close() {
        front.close()
        back.close()
        inbound.join(1000)
        outbound.join(1000)
    }
}
