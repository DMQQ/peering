package pl.dmq.peering.quic

import java.net.InetSocketAddress
import java.nio.channels.DatagramChannel
import java.nio.channels.Selector
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.TimeUnit
import pl.dmq.peering.session.ports.PathDriver
import pl.dmq.peering.session.ports.PathReading
import pl.dmq.peering.session.ports.PeerAddress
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
    relay: RelayRoute?,
    private val factory: HandleFactory,
    label: String,
    /** Whether the peer has yet to show who it is, as a host just dialled has. */
    peerIsUnproven: Boolean,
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

        class FrameJudged(val provesHost: Boolean) : Command

        class Close(val reason: String) : Command

        class MoveTo(val channel: DatagramChannel) : Command

        data object KeepAlive : Command

        class Drive(val driver: PathDriver) : Command

        class Run(val work: () -> Unit) : Command

        class SendFrom(val channel: DatagramChannel) : Command

        class UseRelay(val address: PeerAddress, val token: ByteArray, val stream: PeerAddress?) : Command
    }

    private val commands = ConcurrentLinkedQueue<Command>()
    private val selector: Selector = Selector.open()
    private val sockets = LinkSockets(firstChannel, relay, selector)
    private var handle = 0L
    private var listener: Listener? = null
    private val thread = Thread(::run, label).apply { isDaemon = true }

    private val inbound = InboundFrames(peerIsUnproven) { listener?.onFrame(it) }

    @Volatile private var sample: PathSample? = null

    /** The path a move is waiting to see validated, as local and peer text; only the link thread touches it. */
    private var unvalidated: Pair<String, String>? = null

    private val paths = LinkPaths(sockets) { handle }

    /** The port of the socket packets leave from now. */
    @Volatile
    var localPort: Int = (firstChannel.localAddress as InetSocketAddress).port
        private set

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

    /**
     * What the last frame said about the peer. Until one proves it, frames are capped at 64 KiB and handed over one at a time, so
     * the cap is gone before the next frame's header is read.
     */
    fun frameJudged(provesHost: Boolean) = post(Command.FrameJudged(provesHost))

    /** Puts a packet the peer must acknowledge on the wire; nothing reaches its code. */
    fun keepAlive() = post(Command.KeepAlive)

    /** Sends what is already queued, then ends the connection with [reason]. */
    fun close(reason: String = "closed") = post(Command.Close(reason))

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

    /** Runs [driver] on the link's thread from now on. */
    fun drive(driver: PathDriver) = post(Command.Drive(driver))

    /** Runs [work] on the link's thread, before the driver's next turn. */
    fun run(work: () -> Unit) = post(Command.Run(work))

    /** Sends from [channel], a socket on the phone's new network, without moving the connection: its driver does that. */
    fun sendFrom(channel: DatagramChannel) {
        if (finished) return channel.close()
        post(Command.SendFrom(channel))
    }

    fun useRelay(address: PeerAddress, token: ByteArray, stream: PeerAddress?) = post(Command.UseRelay(address, token.copyOf(), stream))

    private fun post(command: Command) {
        if (finished) return
        commands += command
        selector.wakeup()
    }

    /** The last measurement, taken a few times a second; null before the path has been measured. */
    fun pathSample(): PathSample? = sample

    fun pathReading() = PathReading(paths.silence, sample?.roundTripNanos?.takeIf { it > 0 }?.let { it / 1e9 })

    val isFinished: Boolean get() = finished

    private fun run() {
        var announced = false
        try {
            sockets.registerFirst()
            handle = factory.open(sockets.sending.localText(), peer.text())
            check(handle != 0L) { "the connection could not be created" }
            sockets.bindRelay()
            sockets.carry?.probe(seconds())
            val packet = ByteArray(PACKET)
            var nextSample = 0L
            while (!QuicNative.isEnded(handle)) {
                drainCommands()
                inbound.deliver(handle)
                sockets.carry?.tick(seconds())
                receiveCarried()
                val pathWait = paths.turn()
                flush()
                if (QuicNative.isEnded(handle)) break
                val timer = TimeUnit.NANOSECONDS.toMillis(QuicNative.timeoutNanos(handle).takeIf { it >= 0 } ?: MAX_WAIT_NANOS).coerceIn(1, MAX_WAIT_MILLIS)
                val carried = if (sockets.carry?.needsTimer(seconds()) == true) minOf(timer, PROBE_TICK_MILLIS) else timer
                val waitMillis = pathWait?.let { minOf(carried, (it * MILLIS_PER_SECOND).toLong().coerceAtLeast(1)) } ?: carried
                val ready = selector.select(waitMillis)
                if (ready == 0) QuicNative.onTimeout(handle) else readAll(packet)
                if (!announced && QuicNative.isEstablished(handle)) {
                    announced = true
                    listener?.onEstablished(QuicNative.peerCertificate(handle))
                }
                inbound.deliver(handle)
                reportValidation()
                val now = System.nanoTime()
                if (announced && now >= nextSample) {
                    sample = sampleOf()
                    nextSample = now + SAMPLE_EVERY_NANOS
                }
            }
            flush()
            inbound.deliver(handle, isEnding = true)
        } catch (failure: Exception) {
            if (handle != 0L) QuicNative.close(handle, failure.message.orEmpty())
        } finally {
            finish()
        }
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
                is Command.FrameJudged -> inbound.judged(handle, command.provesHost)
                Command.KeepAlive -> QuicNative.keepAlive(handle)
                is Command.Drive -> paths.driver = command.driver
                is Command.Run -> command.work()
                is Command.SendFrom -> {
                    sockets.add(command.channel)
                    sockets.sendFrom(command.channel)
                    localPort = (command.channel.localAddress as InetSocketAddress).port
                }
                is Command.UseRelay -> sockets.useRelay(command.address, command.token, command.stream, seconds())
            }
        }
    }

    private fun move(channel: DatagramChannel) {
        sockets.add(channel)
        if (QuicNative.migrateSource(handle, channel.localText())) {
            sockets.sendFrom(channel)
            localPort = (channel.localAddress as InetSocketAddress).port
            sockets.carry?.probe(seconds())
            unvalidated = channel.localText() to (sockets.relay?.address ?: peer).text()
        } else {
            sockets.drop(channel)
        }
    }

    private fun reportValidation() {
        val (local, remote) = unvalidated ?: return
        if (!QuicNative.isPathValidated(handle, local, remote)) return
        unvalidated = null
        listener?.onPathValidated()
    }

    private fun flush() {
        val out = ByteArray(PACKET)
        while (true) {
            val length = QuicNative.pollSend(handle, out)
            if (length < 0) return
            sockets.sendPacket(out.copyOf(length), QuicNative.sendDestination(handle), peer)
        }
    }

    private fun readAll(buffer: ByteArray) {
        sockets.readAll(buffer) { from, local, length ->
            if (paths.takes(buffer, length, from)) return@readAll
            if (QuicNative.receive(handle, buffer, length, from.text(), local)) paths.heard()
        }
    }

    /** Packets the relay's TCP port delivered, handed to the connection as if they had come from the relay's UDP address. */
    private fun receiveCarried() {
        val route = sockets.relay ?: return
        sockets.carry?.takeArrived { packet ->
            if (QuicNative.receive(handle, packet, packet.size, route.address.text(), sockets.sending.localText())) paths.heard()
        }
    }

    private fun seconds(): Double = System.nanoTime() / 1e9

    private fun sampleOf(): PathSample? =
        QuicNative.pathSample(handle)?.let {
            PathSample(it[0], it[1], it[2], it[3], it[4], it[5], it[6], it[7])
        }

    private fun finish() {
        finished = true
        val reason = if (handle != 0L) QuicNative.closeReason(handle) else null
        if (handle != 0L) QuicNative.free(handle)
        handle = 0
        sockets.close()
        commands.clear()
        listener?.onClosed(reason)
    }

    companion object {
        private const val PACKET = 2048
        private const val MILLIS_PER_SECOND = 1000
        private const val MAX_WAIT_MILLIS = 1000L
        private const val MAX_WAIT_NANOS = 1_000_000_000L
        private const val PROBE_TICK_MILLIS = 100L
        private const val SAMPLE_EVERY_NANOS = 250_000_000L

        /** The phone's end: dials [peer], which is the relay when [relay] is given. [signer] signs with the Keystore's key. */
        fun dial(channel: DatagramChannel, peer: InetSocketAddress, relay: RelayRoute?, certificate: ByteArray, signer: KeystoreSigner): QuicLink =
            QuicLink(channel, peer, relay, HandleFactory { local, remote -> QuicNative.createClient(certificate, signer, local, remote) }, "peering-quic", peerIsUnproven = true)

        /** The host's end, for tests of the phone's. */
        internal fun serve(channel: DatagramChannel, peer: InetSocketAddress, relay: RelayRoute?, certificate: ByteArray, pkcs8: ByteArray): QuicLink =
            QuicLink(channel, peer, relay, HandleFactory { local, remote -> QuicNative.createServer(certificate, pkcs8, local, remote) }, "peering-quic-host", peerIsUnproven = false)
    }
}
