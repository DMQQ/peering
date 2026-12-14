package pl.dmq.peering.quic

import java.net.InetAddress
import java.net.InetSocketAddress
import java.nio.ByteBuffer
import java.nio.channels.DatagramChannel
import java.security.KeyFactory
import java.security.Signature
import java.security.spec.PKCS8EncodedKeySpec
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import pl.dmq.peering.wire.Frame

/** An identity made by the native side: nothing in the repository holds a key. */
class TestIdentity(name: String) {
    val certificate: ByteArray
    val pkcs8: ByteArray

    init {
        val made = QuicNative.selfSignedIdentity(name)
        certificate = made[0]
        pkcs8 = made[1]
    }

    /** Signs as the Android Keystore does, through the JCA's `Signature` on a key the caller never reads. */
    fun signer(onSign: () -> Unit = {}): KeystoreSigner {
        val key = KeyFactory.getInstance("EC").generatePrivate(PKCS8EncodedKeySpec(pkcs8))
        return KeystoreSigner { message ->
            onSign()
            Signature.getInstance("SHA256withECDSA").run {
                initSign(key)
                update(message)
                sign()
            }
        }
    }
}

fun loopbackChannel(): DatagramChannel = DatagramChannel.open().apply { bind(InetSocketAddress(InetAddress.getLoopbackAddress(), 0)) }

val DatagramChannel.address: InetSocketAddress get() = localAddress as InetSocketAddress

/** Records what a link reports, and lets a test wait for it without sleeping on a guess. */
class Recorder : QuicLink.Listener {
    val frames = CopyOnWriteArrayList<Frame>()
    @Volatile var peerCertificate: ByteArray? = null
    @Volatile var closedReason: String? = null
    private val established = CountDownLatch(1)
    private val pathValidated = CountDownLatch(1)
    private val closed = CountDownLatch(1)

    override fun onEstablished(peerCertificate: ByteArray?) {
        this.peerCertificate = peerCertificate
        established.countDown()
    }

    override fun onPathValidated() {
        pathValidated.countDown()
    }

    fun awaitPathValidated(): Boolean = pathValidated.await(PATIENCE, TimeUnit.SECONDS)

    override fun onFrame(frame: Frame) {
        frames += frame
    }

    override fun onClosed(reason: String?) {
        closedReason = reason
        closed.countDown()
    }

    fun awaitEstablished(): Boolean = established.await(PATIENCE, TimeUnit.SECONDS)

    fun awaitClosed(): Boolean = closed.await(PATIENCE, TimeUnit.SECONDS)

    val isClosed: Boolean get() = closed.count == 0L

    /** Waits until [count] frames have arrived. */
    fun awaitFrames(count: Int): List<Frame> {
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(PATIENCE)
        while (frames.size < count && System.nanoTime() < deadline) Thread.onSpinWait()
        return frames.toList()
    }

    companion object {
        const val PATIENCE = 10L
    }
}

/** A relay for one pair of ends: a datagram with a token in front goes to the other end with the token stripped. */
class FakeRelay(private val hostToken: ByteArray, private val phoneToken: ByteArray) : AutoCloseable {
    private val channel = loopbackChannel()
    val address: InetSocketAddress = channel.address
    @Volatile private var host: java.net.SocketAddress? = null
    @Volatile private var phone: java.net.SocketAddress? = null
    @Volatile private var running = true
    private val thread = Thread {
        val buffer = ByteBuffer.allocate(4096)
        while (running) {
            buffer.clear()
            val from = try {
                channel.receive(buffer)
            } catch (_: Exception) {
                return@Thread
            } ?: continue
            buffer.flip()
            if (buffer.remaining() < TOKEN) continue
            val token = ByteArray(TOKEN).also(buffer::get)
            val fromHost = token.contentEquals(hostToken)
            when {
                fromHost -> host = from
                token.contentEquals(phoneToken) -> phone = from
                else -> continue
            }
            if (!buffer.hasRemaining()) continue
            (if (fromHost) phone else host)?.let { channel.send(buffer, it) }
        }
    }.apply {
        isDaemon = true
        start()
    }

    override fun close() {
        running = false
        channel.close()
        thread.join(1000)
    }

    private companion object {
        const val TOKEN = 16
    }
}
