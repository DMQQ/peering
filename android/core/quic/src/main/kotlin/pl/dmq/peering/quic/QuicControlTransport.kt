package pl.dmq.peering.quic

import java.io.IOException
import java.nio.channels.DatagramChannel
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeout
import pl.dmq.peering.session.ports.ControlTransport
import pl.dmq.peering.session.ports.DirectPaths
import pl.dmq.peering.session.ports.PathDriver
import pl.dmq.peering.session.ports.PathReading
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrameDecoder
import pl.dmq.peering.wire.FrameEncoder
import pl.dmq.peering.wire.MessageKind

/**
 * A QUIC connection as the byte pipe the session layer reads and writes. Reading yields each frame that arrived, framed again as
 * the session's decoder expects; writing takes framed bytes and sends each frame on the stream or datagram its kind belongs on.
 * Picture and sound arrive here too, already put back together.
 */
class QuicControlTransport private constructor(
    private val link: QuicLink,
    private val newSocket: (() -> DatagramChannel)?,
) : ControlTransport {
    private val incoming = Channel<ByteArray>(Channel.UNLIMITED)
    private val decoder = FrameDecoder()
    private val writing = Any()
    private val closed = AtomicBoolean(false)
    @Volatile private var certificate: ByteArray? = null

    override val received: Flow<ByteArray> = incoming.receiveAsFlow()

    override suspend fun send(bytes: ByteArray) {
        val frames = synchronized(writing) {
            decoder.push(bytes)
            buildList { while (true) add(decoder.next() ?: break) }
        }
        for (frame in frames) {
            if (!link.send(frame)) throw IOException("the connection is closed")
        }
    }

    override val isQuic: Boolean = true

    override fun keepAlive() = link.keepAlive()

    override fun frameJudged(provesHost: Boolean) = link.frameJudged(provesHost)

    /** Tells the host the phone is leaving, then ends the connection: the link sends what is queued before it closes. */
    override fun close() {
        if (closed.compareAndSet(false, true)) {
            link.send(Frame(MessageKind.Goodbye, ByteArray(0)))
            link.close("closed")
        }
    }

    override fun peerPublicKey(): ByteArray? = certificate?.let(PublicKeys::pointOf)

    /** The link's measurements, for the session to adapt to and report. */
    fun pathSample(): PathSample? = link.pathSample()

    override val pathReading: PathReading get() = link.pathReading()

    /** What to call when the path a move went onto validates. */
    @Volatile
    private var pathValidated: (() -> Unit)? = null

    override val reportsPathValidation: Boolean get() = true

    override fun onPathValidated(listener: () -> Unit) {
        pathValidated = listener
    }

    /**
     * Moves the connection onto a socket on the phone's new network, keeping the session, its streams and its keys. A network
     * with no usable socket is not a failure of the session: the connection carries on where it was.
     */
    override fun followNetwork(): Boolean {
        link.moveTo(openSocket() ?: return false)
        return true
    }

    override val directPaths: DirectPaths = object : DirectPaths {
        override val localPort: Int get() = link.localPort

        override fun drive(driver: PathDriver) = link.drive(driver)

        override fun post(work: () -> Unit) = link.run(work)

        override fun openNewSocket(): Boolean {
            link.sendFrom(openSocket() ?: return false)
            return true
        }

        override fun useRelay(relay: PeerAddress, token: ByteArray, stream: PeerAddress?) = link.useRelay(relay, token, stream)
    }

    private fun openSocket(): DatagramChannel? = try {
        newSocket?.invoke()
    } catch (failure: IOException) {
        null
    }

    companion object {
        /**
         * Starts [link] and waits for its handshake. Throws [IOException] when the connection ends first or [timeoutMillis] passes.
         * The caller checks [peerPublicKey] against its pin once this returns.
         */
        suspend fun open(link: QuicLink, timeoutMillis: Long, newSocket: (() -> DatagramChannel)? = null): QuicControlTransport {
            val transport = QuicControlTransport(link, newSocket)
            try {
                withTimeout(timeoutMillis) { transport.establish() }
            } catch (failure: Exception) {
                link.close("not established")
                transport.incoming.close()
                throw if (failure is CancellationException && failure !is kotlinx.coroutines.TimeoutCancellationException) failure else IOException(failure.message ?: "the connection could not be made", failure)
            }
            return transport
        }
    }

    private suspend fun establish() = suspendCancellableCoroutine { continuation ->
        val resumed = AtomicBoolean(false)
        link.start(object : QuicLink.Listener {
            override fun onEstablished(peerCertificate: ByteArray?) {
                certificate = peerCertificate
                if (resumed.compareAndSet(false, true)) continuation.resume(Unit)
            }

            override fun onPathValidated() {
                pathValidated?.invoke()
            }

            override fun onFrame(frame: Frame) {
                incoming.trySend(FrameEncoder.encode(frame.kind, frame.payload))
            }

            override fun onClosed(reason: String?) {
                // No reason is an idle timeout: nobody closed it, so it must not read as the host hanging up.
                incoming.close(if (reason == null) IOException("the connection went silent") else null)
                if (resumed.compareAndSet(false, true)) continuation.resumeWithException(IOException(reason ?: "the connection ended before it was established"))
            }
        })
        continuation.invokeOnCancellation { link.close("cancelled") }
    }
}
