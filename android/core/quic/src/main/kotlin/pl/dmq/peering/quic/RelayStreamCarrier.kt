package pl.dmq.peering.quic

import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket
import java.util.concurrent.LinkedBlockingQueue

/** One way of carrying this end's packets to the relay besides UDP. */
internal interface PacketCarrier {
    val isClosed: Boolean

    /** Queues one packet; an empty one is the bare-token bind. */
    fun send(packet: ByteArray)

    fun close()
}

/**
 * The relay's TCP port carrying this end's QUIC packets, for a network that blocks UDP to the relay. It presents the token once, then
 * each direction is a run of frames. Connecting, reading and writing happen on threads of its own, so the link's thread never waits
 * on the network here. [onPacket] and [onFailed] are called from those threads.
 */
internal class RelayStreamCarrier(
    private val address: InetSocketAddress,
    private val token: ByteArray,
    private val onPacket: (ByteArray) -> Unit,
    private val onFailed: () -> Unit,
) : PacketCarrier {
    private val outgoing = LinkedBlockingQueue<ByteArray>()
    private val socket = Socket()

    @Volatile private var closed = false

    init {
        Thread(::read, "peering-relay-tcp-read").apply { isDaemon = true }.start()
    }

    override val isClosed: Boolean get() = closed

    override fun send(packet: ByteArray) {
        if (!closed) outgoing += RelayStreamFrames.frame(packet)
    }

    override fun close() {
        closed = true
        runCatching { socket.close() }
        outgoing.clear()
        outgoing += ByteArray(0)
    }

    private fun read() {
        try {
            socket.tcpNoDelay = true
            socket.connect(address, CONNECT_TIMEOUT_MILLIS)
            socket.getOutputStream().apply {
                write(token)
                flush()
            }
            Thread(::write, "peering-relay-tcp-write").apply { isDaemon = true }.start()
            val decoder = RelayStreamFrames.Decoder()
            val buffer = ByteArray(BUFFER)
            val input = socket.getInputStream()
            while (!closed) {
                val count = input.read(buffer)
                if (count < 0) break
                decoder.append(buffer, count).forEach(onPacket)
            }
        } catch (_: IOException) {
        }
        fail()
    }

    private fun write() {
        try {
            val output = socket.getOutputStream()
            while (!closed) {
                val bytes = outgoing.take()
                if (bytes.isEmpty()) break
                output.write(bytes)
                output.flush()
            }
        } catch (_: IOException) {
            fail()
        } catch (_: InterruptedException) {
        }
    }

    private fun fail() {
        if (closed) return
        close()
        onFailed()
    }

    private companion object {
        const val CONNECT_TIMEOUT_MILLIS = 5000
        const val BUFFER = 4096
    }
}
