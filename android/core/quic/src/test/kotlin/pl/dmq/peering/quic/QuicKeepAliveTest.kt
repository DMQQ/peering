package pl.dmq.peering.quic

import java.net.InetSocketAddress
import java.nio.ByteBuffer
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

class QuicKeepAliveTest {
    private val host = TestIdentity("host")
    private val phone = TestIdentity("phone")
    private val wire = CountingForwarder()
    private val links = mutableListOf<QuicLink>()

    @After
    fun tearDown() {
        links.forEach { it.close("test over") }
        wire.close()
    }

    @Test
    fun eachKeepAlivePutsAPacketOnTheWireAndHandsTheHostNothing() {
        val hostChannel = loopbackChannel()
        val phoneChannel = loopbackChannel()
        wire.join(phoneChannel.address, hostChannel.address)
        val hostHears = Recorder()
        val phoneHears = Recorder()
        val hostLink = QuicLink.serve(hostChannel, wire.address, null, host.certificate, host.pkcs8).also(links::add)
        hostLink.start(hostHears)
        val link = QuicLink.dial(phoneChannel, wire.address, null, phone.certificate, phone.signer()).also(links::add)
        link.start(phoneHears)
        assertTrue(phoneHears.awaitEstablished() && hostHears.awaitEstablished())

        // More rounds than the handshake's trailing acknowledgements could account for.
        repeat(20) {
            val before = wire.fromPhone.get()
            link.keepAlive()
            assertTrue("no packet left for keep alive $it", wire.awaitFromPhone(before + 1))
        }
        link.send(Frame(MessageKind.Ping, ByteArray(0)))

        assertEquals(listOf(MessageKind.Ping), hostHears.awaitFrames(1).map { it.kind })
    }

    /** Passes datagrams between the two ends, counting the phone's. */
    private class CountingForwarder : AutoCloseable {
        private val channel = loopbackChannel()
        val address: InetSocketAddress = channel.address
        val fromPhone = AtomicInteger()
        private var thread: Thread? = null

        fun join(phone: InetSocketAddress, host: InetSocketAddress) {
            thread = Thread {
                val buffer = ByteBuffer.allocate(4096)
                while (channel.isOpen) {
                    buffer.clear()
                    val from = runCatching { channel.receive(buffer) }.getOrNull() ?: continue
                    buffer.flip()
                    if (from == phone) fromPhone.incrementAndGet()
                    runCatching { channel.send(buffer, if (from == phone) host else phone) }
                }
            }.apply {
                isDaemon = true
                start()
            }
        }

        fun awaitFromPhone(count: Int): Boolean {
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(2)
            while (fromPhone.get() < count && System.nanoTime() < deadline) Thread.onSpinWait()
            return fromPhone.get() >= count
        }

        override fun close() {
            channel.close()
            thread?.join(1000)
        }
    }
}
