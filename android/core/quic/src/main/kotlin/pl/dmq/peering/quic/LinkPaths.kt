package pl.dmq.peering.quic

import java.net.InetSocketAddress
import java.security.SecureRandom
import pl.dmq.peering.session.path.DirectProbe
import pl.dmq.peering.session.ports.EchoReply
import pl.dmq.peering.session.ports.PathChange
import pl.dmq.peering.session.ports.PathDriver
import pl.dmq.peering.session.ports.PathInUse
import pl.dmq.peering.session.ports.PathSockets
import pl.dmq.peering.session.ports.PeerAddress

/** The path side of one [QuicLink]: what its [PathDriver] sees and does, on the link's thread. */
internal class LinkPaths(private val sockets: LinkSockets, private val handle: () -> Long) : PathSockets {
    var driver: PathDriver? = null
    private val random = SecureRandom()
    @Volatile private var lastHeardNanos: Long? = null
    private val replies = mutableListOf<EchoReply>()

    private class Question(val bytes: ByteArray, val sentNanos: Long)

    /** The last few questions per address: one goes every quarter second and a slow round trip answers an earlier one. */
    private val questions = mutableMapOf<InetSocketAddress, ArrayDeque<Question>>()

    fun heard() {
        lastHeardNanos = System.nanoTime()
    }

    /** True when [packet] is an echo answer, which quiche must not see. */
    fun takes(packet: ByteArray, length: Int, from: InetSocketAddress): Boolean {
        if (length == 0 || packet[0] != 0.toByte()) return false
        val answer = packet.copyOf(length)
        if (!DirectProbe.isReply(answer)) return false
        val asked = questions[from] ?: return true
        val question = asked.firstOrNull { DirectProbe.answers(answer, it.bytes) } ?: return true
        asked -= question
        replies += EchoReply(from.peer(), (System.nanoTime() - question.sentNanos) / NANOS)
        return true
    }

    /** Lets the driver act, and returns the seconds until it wants another turn, or null with no driver. */
    fun turn(): Double? {
        val driver = driver ?: return null
        for (line in QuicNative.pathEvents(handle()).lineSequence()) {
            val change = CHANGES[line.substringBefore(' ')] ?: continue
            val peer = parse(line.substringAfter(' '))?.peer() ?: continue
            driver.onPathChange(change, peer, this)
        }
        return driver.drive(this, System.nanoTime() / NANOS)
    }

    override val relay: PeerAddress? get() = sockets.relay?.address?.peer()

    override val pathInUse: PathInUse?
        get() {
            val peer = QuicNative.pathPeer(handle())?.let(::parse) ?: return null
            val roundTripNanos = QuicNative.pathSample(handle())?.first() ?: return null
            return PathInUse(peer.peer(), roundTripNanos / NANOS)
        }

    /** Read from the session's thread too. */
    override val silence: Double? get() = lastHeardNanos?.let { (System.nanoTime() - it) / NANOS }

    override val spareIds: Int get() = QuicNative.spareIds(handle())

    override fun echo(address: PeerAddress) {
        val to = address.socket() ?: return
        val question = DirectProbe.request { size -> ByteArray(size).also(random::nextBytes) }
        val asked = questions.getOrPut(to) { ArrayDeque() }
        asked += Question(question, System.nanoTime())
        if (asked.size > KEPT_QUESTIONS) asked.removeFirst()
        sockets.send(question, to)
    }

    override fun takeEchoReplies(): List<EchoReply> = replies.toList().also { replies.clear() }

    override fun knock(address: PeerAddress) {
        address.socket()?.let { sockets.send(ByteArray(1), it) }
    }

    override fun isValidated(address: PeerAddress): Boolean =
        address.socket()?.let { QuicNative.isPathValidated(handle(), sockets.sending.localText(), it.text()) } == true

    override fun probe(address: PeerAddress): Boolean =
        address.socket()?.let { QuicNative.probePath(handle(), sockets.sending.localText(), it.text()) } == true

    override fun migrate(address: PeerAddress): Boolean =
        address.socket()?.let { QuicNative.migrate(handle(), sockets.sending.localText(), it.text()) } == true

    override fun refreshRelayBinding() = sockets.bindRelay()

    private fun InetSocketAddress.peer() = PeerAddress(address?.hostAddress?.substringBefore('%') ?: hostString, port)

    /** Numeric addresses only reach here, so nothing is looked up. */
    private fun PeerAddress.socket(): InetSocketAddress? = InetSocketAddress(host, port).takeUnless { it.isUnresolved }

    private companion object {
        const val NANOS = 1e9
        const val KEPT_QUESTIONS = 4
        val CHANGES = mapOf("v" to PathChange.VALIDATED, "f" to PathChange.FAILED_VALIDATION, "c" to PathChange.CLOSED)
    }
}
