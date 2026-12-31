package pl.dmq.peering.session.controller

import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.receiveAsFlow
import pl.dmq.peering.session.flows.ScriptedPairingHost
import pl.dmq.peering.session.ports.ControlTransport
import pl.dmq.peering.session.ports.PathReading
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrameDecoder
import pl.dmq.peering.wire.FrameEncoder
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.ServerHello
import pl.dmq.peering.wire.VIDEO_SECRET_SIZE
import pl.dmq.peering.wire.VideoKeyGrant
import pl.dmq.peering.wire.WireJson
import pl.dmq.peering.wire.toBase64

/**
 * The Mac's side of the control connections a controller opens. Each connection runs its own handshake through
 * [ScriptedPairingHost]; pings are answered here unless [answersPings] is cleared, and a video key request is granted.
 * [declare] edits the server hello, so a test can make the host declare the capabilities it needs.
 */
class ScriptedMac(
    private val declare: (ServerHello) -> ServerHello = { it },
    private val alreadyPaired: Boolean = true,
    private val qrSecret: ByteArray? = null,
    private val refusal: String? = null,
    private val garbledHandshake: Boolean = false,
    /** Whether its connections are QUIC: the picture and sound come on them, and no second connection or relay lane is opened. */
    private val quic: Boolean = false,
    /** Whether its QUIC connections say when a moved path validates, as the real transport does. */
    private val reportsValidation: Boolean = false,
    /** Whether a connection validates its new path before it returns from following the network, as the link thread may. */
    private val validatesWhileFollowing: Boolean = false,
    /** Whether its QUIC connections can move between paths, as the real ones can. */
    private val movable: Boolean = false,
    /** Frames it writes in the same read as a handshake frame of a kind, as a real host does with its catalogue behind the hello. */
    private val rightBehind: Map<MessageKind, List<Frame>> = emptyMap(),
) {
    val connections = mutableListOf<MacConnection>()

    var answersPings = true

    /** While set, pongs are kept back instead of delivered, as a host whose answer is late; [releasePongs] delivers them. */
    var holdsPongs = false
    private val heldPongs = mutableListOf<Pair<MacConnection, Frame>>()

    fun releasePongs() {
        holdsPongs = false
        heldPongs.forEach { (connection, pong) -> connection.deliverPong(pong) }
        heldPongs.clear()
    }

    /** A frame kind the Mac reads and never answers, as a host that hangs at that step does. */
    var silentOn: MessageKind? = null

    /** A frame kind that makes the Mac drop the connection instead of answering. */
    var dropsOn: MessageKind? = null

    val videoSecret = ByteArray(VIDEO_SECRET_SIZE) { 7 }

    fun newConnection(): MacConnection = MacConnection().also { connections += it }

    inner class MacConnection : ControlTransport {
        private val inbound = Channel<ByteArray>(Channel.UNLIMITED)
        private val decoder = FrameDecoder()
        val host = ScriptedPairingHost(alreadyPaired = alreadyPaired, qrSecret = qrSecret, refusal = refusal)

        /** Every frame the phone wrote on this connection, in order. */
        val phoneFrames = mutableListOf<Frame>()

        var closed = false
            private set

        override val isQuic: Boolean = quic

        override val directPaths: ScriptedPaths? = if (movable) ScriptedPaths() else null

        /** What its transport measures; a test sets it. */
        override var pathReading: PathReading? = null

        var keepAlives = 0
            private set

        override fun keepAlive() {
            keepAlives += 1
        }

        /** How many times the phone asked this connection to follow it onto a new network. */
        var networkFollows = 0
            private set

        private var validated: (() -> Unit)? = null

        override val reportsPathValidation: Boolean = quic && reportsValidation

        override fun onPathValidated(listener: () -> Unit) {
            validated = listener
        }

        /** The path the phone moved onto validates. */
        fun validatePath() {
            validated?.invoke()
        }

        override fun followNetwork(): Boolean {
            networkFollows += 1
            if (validatesWhileFollowing) validatePath()
            return quic
        }

        override val received: Flow<ByteArray> = inbound.receiveAsFlow()

        override suspend fun send(bytes: ByteArray) {
            decoder.push(bytes)
            while (true) {
                val frame = decoder.next() ?: break
                phoneFrames += frame
                answer(frame)
            }
        }

        override fun close() {
            closed = true
            inbound.close()
        }

        /** The Mac's end closes: the phone reads the end of the stream. */
        fun hostCloses() {
            inbound.close()
        }

        override fun peerPublicKey(): ByteArray = ScriptedPairingHost.HOST_KEY

        /** Writes [frame] from the Mac to the phone, as the host would. */
        fun deliver(frame: Frame) {
            deliverBytes(FrameEncoder.encode(frame.kind, frame.payload))
        }

        /** The datagram path pings the phone sent on this connection. */
        val pathPings = mutableListOf<Frame>()

        /** Writes bytes that are not a well-formed frame, as a broken host would. */
        fun deliverBytes(bytes: ByteArray) {
            inbound.trySend(bytes)
        }

        private fun answer(frame: Frame) {
            if (frame.kind == silentOn) return
            if (frame.kind == dropsOn) return hostCloses()
            when (frame.kind) {
                MessageKind.Ping -> if (answersPings) {
                    val pong = Frame(MessageKind.Pong, frame.payload)
                    if (holdsPongs) heldPongs += this to pong else deliver(pong)
                }
                MessageKind.PathPing -> pathPings += frame
                MessageKind.VideoKeyRequest -> deliver(videoKey())
                MessageKind.ClientHello -> if (garbledHandshake) deliverBytes(ZERO_LENGTH_FRAME) else relayHandshake(frame)
                else -> relayHandshake(frame)
            }
        }

        fun deliverPong(pong: Frame) = deliver(pong)

        private fun relayHandshake(frame: Frame) {
            host.receive(FrameEncoder.encode(frame.kind, frame.payload)).forEach { answer ->
                val together = listOf(declared(answer)) + rightBehind[answer.kind].orEmpty()
                deliverBytes(together.map { FrameEncoder.encode(it.kind, it.payload) }.reduce(ByteArray::plus))
            }
        }

        private fun declared(frame: Frame): Frame {
            if (frame.kind != MessageKind.ServerHello) return frame
            val hello = WireJson.decodeFromString(ServerHello.serializer(), frame.payload.decodeToString())
            return Frame(MessageKind.ServerHello, WireJson.encodeToString(ServerHello.serializer(), declare(hello)).toByteArray())
        }

        private fun videoKey(): Frame {
            val grant = VideoKeyGrant(videoSecret.toBase64())
            return Frame(MessageKind.VideoKey, WireJson.encodeToString(VideoKeyGrant.serializer(), grant).toByteArray())
        }
    }
}

/** A frame that declares no length, which no reader can step over. */
private val ZERO_LENGTH_FRAME = byteArrayOf(0, 0, 0, 0)
