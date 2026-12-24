package pl.dmq.peering.quic

import java.io.IOException
import java.net.InetSocketAddress
import java.nio.ByteBuffer
import java.nio.channels.DatagramChannel
import java.nio.channels.SelectionKey
import java.nio.channels.Selector
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.TimeUnit
import pl.dmq.peering.wire.Frame

internal fun interface HandleFactory {
    fun open(local: String, peer: String): Long
}

/**
 * One QUIC connection on its own thread: it owns the sockets, runs the connection's timer, and hands frames to a [Listener]. Every
 * call into the native connection is made from that thread, so no lock is needed around it.
 */
class QuicLink internal constructor(
    firstChannel: DatagramChannel,
    private val peer: InetSocketAddress,
    private val relay: RelayRoute?,
    private val factory: HandleFactory,
    label: String,
) {
    interface Listener {
        /** The handshake is done; [peerCertificate] (DER) is for the caller to check against its pin. */
        fun onEstablished(peerCertificate: ByteArray?)

        fun onFrame(frame: Frame)

        /** The path a move went onto is validated, at once for one quiche had validated before. Called once per move. */
        fun onPathValidated() {}

        /** Once: the peer or the connection ended it, or [close] did. [reason] is what was said, when anything was. */
        fun onClosed(reason: String?)
    }

    private sealed interface Command {
        class Send(val frame: Frame) : Command

        class Close(val reason: String) : Command

        class MoveTo(val channel: DatagramChannel) : Command

        data object KeepAlive : Command
    }

    private val commands = ConcurrentLinkedQueue<Command>()
    private val selector: Selector = Selector.open()
    private val channels = mutableListOf(firstChannel)
    private var sending: DatagramChannel = firstChannel
    private var handle = 0L
    private var listener: Listener? = null
    private val thread = Thread(::run, label).apply { isDaemon = true }

    @Volatile private var sample: PathSample? = null

    /** The path a move is waiting to see validated, as local and peer text; only the link thread touches it. */
    private var unvalidated: Pair<String, String>? = null

    private val carry: RelayCarry? = relay?.let { route ->
        RelayCarry(route, sendUdp = { send(ByteBuffer.wrap(it), route.address) }, wake = { runCatching { selector.wakeup() } })
    }

    @Volatile private var finished = false

    /** Starts the connection. [listener] hears from the link's thread. */
    fun start(listener: Listener) {
        this.listener = listener
        thread.start()
    }

    /** Queues a frame. False once the link has ended. Picture, sound and pointer kinds go as datagrams, the rest on their streams. */
    fun send(frame: Frame): Boolean {
        if (finished) return false
        commands += Command.Send(frame)
        selector.wakeup()
        return true
    }

    /** Puts a packet the peer must acknowledge on the wire; nothing reaches its code. */
    fun keepAlive() {
        if (finished) return
        commands += Command.KeepAlive
        selector.wakeup()
    }

    /** Sends what is already queued, then ends the connection with [reason]. */
    fun close(reason: String = "closed") {
        if (finished) return
        commands += Command.Close(reason)
        selector.wakeup()
    }

    /**
     * Moves the connection onto [channel], a socket on the phone's new network. The connection, its streams and its keys stay; only
     * the path changes. It is refused (the link carries on unmoved) when the host has no connection id left to move with.
     */
    fun moveTo(channel: DatagramChannel) {
        if (finished) {
            channel.close()
            return
        }
        commands += Command.MoveTo(channel)
        selector.wakeup()
    }

    /** The last measurement, taken a few times a second; null before the path has been measured. */
    fun pathSample(): PathSample? = sample

    val isFinished: Boolean get() = finished

    private fun run() {
        var announced = false
        try {
            channels.forEach(::register)
            handle = factory.open(channels.first().localText(), peer.text())
            check(handle != 0L) { "the connection could not be created" }
            bindRelay()
            carry?.probe(seconds())
            val packet = ByteArray(PACKET)
            var nextSample = 0L
            while (!QuicNative.isEnded(handle)) {
                drainCommands()
                carry?.tick(seconds())
                receiveCarried()
                flush()
                if (QuicNative.isEnded(handle)) break
                val timer = TimeUnit.NANOSECONDS.toMillis(QuicNative.timeoutNanos(handle).takeIf { it >= 0 } ?: MAX_WAIT_NANOS).coerceIn(1, MAX_WAIT_MILLIS)
                val waitMillis = if (carry?.needsTimer(seconds()) == true) minOf(timer, PROBE_TICK_MILLIS) else timer
                val ready = selector.select(waitMillis)
                if (ready == 0) QuicNative.onTimeout(handle) else readAll(packet)
                if (!announced && QuicNative.isEstablished(handle)) {
                    announced = true
                    listener?.onEstablished(QuicNative.peerCertificate(handle))
                }
                deliverFrames()
                reportValidation()
                val now = System.nanoTime()
                if (announced && now >= nextSample) {
                    sample = sampleOf()
                    nextSample = now + SAMPLE_EVERY_NANOS
                }
            }
            flush()
            deliverFrames()
        } catch (failure: Exception) {
            if (handle != 0L) QuicNative.close(handle, failure.message.orEmpty())
        } finally {
            finish()
        }
    }

    private fun register(channel: DatagramChannel) {
        channel.configureBlocking(false)
        channel.register(selector, SelectionKey.OP_READ, channel)
    }

    private fun drainCommands() {
        while (true) {
            when (val command = commands.poll() ?: return) {
                is Command.Send -> QuicNative.sendFrame(handle, command.frame.kind.byte, command.frame.payload)
                is Command.Close -> {
                    // What is queued goes out first: once a close is queued the connection emits only that.
                    flush()
                    QuicNative.close(handle, command.reason)
                }
                is Command.MoveTo -> move(command.channel)
                Command.KeepAlive -> QuicNative.keepAlive(handle)
            }
        }
    }

    private fun move(channel: DatagramChannel) {
        register(channel)
        channels += channel
        if (QuicNative.migrateSource(handle, channel.localText())) {
            sending = channel
            carry?.probe(seconds())
            unvalidated = channel.localText() to (relay?.address ?: peer).text()
        } else {
            channels -= channel
            channel.close()
        }
    }

    private fun reportValidation() {
        val (local, remote) = unvalidated ?: return
        if (!QuicNative.isPathValidated(handle, local, remote)) return
        unvalidated = null
        listener?.onPathValidated()
    }

    private fun bindRelay() {
        val route = relay ?: return
        send(ByteBuffer.wrap(route.token), route.address)
    }

    private fun flush() {
        val out = ByteArray(PACKET)
        while (true) {
            val length = QuicNative.pollSend(handle, out)
            if (length < 0) return
            val destination = QuicNative.sendDestination(handle)
            val toRelay = relay != null && destination == relay.address.text()
            when {
                toRelay && carry?.carrying == true -> carry.send(out.copyOf(length))
                toRelay -> send(ByteBuffer.wrap(relay!!.token + out.copyOf(length)), relay.address)
                else -> send(ByteBuffer.wrap(out.copyOf(length)), parse(destination) ?: peer)
            }
        }
    }

    /** A datagram the socket will not take now is dropped, as the network might: QUIC resends what matters. */
    private fun send(bytes: ByteBuffer, to: InetSocketAddress) {
        try {
            sending.send(bytes, to)
        } catch (_: IOException) {
        }
    }

    private fun readAll(buffer: ByteArray) {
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
                QuicNative.receive(handle, buffer, wrapped.position(), from.text(), local)
            }
        }
        keys.clear()
    }

    /** Packets the relay's TCP port delivered, handed to the connection as if they had come from the relay's UDP address. */
    private fun receiveCarried() {
        val route = relay ?: return
        carry?.takeArrived { packet ->
            QuicNative.receive(handle, packet, packet.size, route.address.text(), sending.localText())
        }
    }

    private fun seconds(): Double = System.nanoTime() / 1e9

    private fun deliverFrames() {
        val packed = try {
            QuicNative.takeFrames(handle)
        } catch (failure: IllegalStateException) {
            QuicNative.close(handle, "unreadable stream")
            null
        } ?: return
        QuicFrames.unpack(packed).forEach { listener?.onFrame(it) }
    }

    private fun sampleOf(): PathSample? =
        QuicNative.pathSample(handle)?.let {
            PathSample(it[0], it[1], it[2], it[3], it[4], it[5], it[6], it[7])
        }

    private fun finish() {
        finished = true
        val reason = if (handle != 0L) QuicNative.closeReason(handle) else null
        if (handle != 0L) QuicNative.free(handle)
        handle = 0
        carry?.close()
        channels.forEach { runCatching { it.close() } }
        runCatching { selector.close() }
        commands.clear()
        listener?.onClosed(reason)
    }

    companion object {
        private const val PACKET = 2048
        private const val MAX_WAIT_MILLIS = 1000L
        private const val MAX_WAIT_NANOS = 1_000_000_000L
        private const val PROBE_TICK_MILLIS = 100L
        private const val SAMPLE_EVERY_NANOS = 250_000_000L

        /** The phone's end: dials [peer], which is the relay when [relay] is given. [signer] signs with the Keystore's key. */
        fun dial(channel: DatagramChannel, peer: InetSocketAddress, relay: RelayRoute?, certificate: ByteArray, signer: KeystoreSigner): QuicLink =
            QuicLink(channel, peer, relay, HandleFactory { local, remote -> QuicNative.createClient(certificate, signer, local, remote) }, "peering-quic")

        /** The host's end, for tests of the phone's. */
        internal fun serve(channel: DatagramChannel, peer: InetSocketAddress, relay: RelayRoute?, certificate: ByteArray, pkcs8: ByteArray): QuicLink =
            QuicLink(channel, peer, relay, HandleFactory { local, remote -> QuicNative.createServer(certificate, pkcs8, local, remote) }, "peering-quic-host")
    }
}
