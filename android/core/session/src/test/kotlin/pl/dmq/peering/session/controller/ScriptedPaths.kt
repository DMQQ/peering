package pl.dmq.peering.session.controller

import pl.dmq.peering.session.ports.DirectPaths
import pl.dmq.peering.session.ports.EchoReply
import pl.dmq.peering.session.ports.PathChange
import pl.dmq.peering.session.ports.PathDriver
import pl.dmq.peering.session.ports.PathInUse
import pl.dmq.peering.session.ports.PathSockets
import pl.dmq.peering.session.ports.PeerAddress

/** A movable connection's sockets and thread, turned by the test: [turn] is one pass of the link's loop. */
class ScriptedPaths : DirectPaths, PathSockets {
    private val posted = mutableListOf<() -> Unit>()
    private var driver: PathDriver? = null
    private val replies = mutableListOf<EchoReply>()

    /** What was sent and done on the sockets, in order. */
    val done = mutableListOf<String>()

    /** How long the computer has been quiet, as the connection counts it. */
    override var silence: Double? = 0.0
    override var localPort = 40_000
    var hasNetwork = true
    override var pathInUse: PathInUse? = null

    override var relay: PeerAddress? = PeerAddress("198.51.100.1", 4500)
    var relayToken: ByteArray? = null

    override fun drive(driver: PathDriver) {
        posted += { this.driver = driver }
    }

    override fun post(work: () -> Unit) {
        posted += work
    }

    override fun openNewSocket(): Boolean {
        if (hasNetwork) done += "new socket"
        return hasNetwork
    }

    override fun useRelay(relay: PeerAddress, token: ByteArray, stream: PeerAddress?) {
        posted += {
            this.relay = PeerAddress("198.51.100.2", relay.port)
            relayToken = token
        }
    }

    fun turn(now: Double) {
        while (posted.isNotEmpty()) posted.removeAt(0)()
        driver?.drive(this, now)
    }

    /** [address] answers the echo, [roundTrip] seconds after the question. */
    fun answers(address: PeerAddress, now: Double, roundTrip: Double = 0.02) {
        replies += EchoReply(address, roundTrip)
        turn(now)
    }

    fun validates(address: PeerAddress) {
        driver?.onPathChange(PathChange.VALIDATED, address, this)
    }

    override val spareIds: Int = 3

    override fun echo(address: PeerAddress) {
        done += "echo ${address.host}"
    }

    override fun takeEchoReplies(): List<EchoReply> = replies.toList().also { replies.clear() }

    override fun knock(address: PeerAddress) {
        done += "knock ${address.host}"
    }

    override fun isValidated(address: PeerAddress) = false

    override fun probe(address: PeerAddress): Boolean {
        done += "probe ${address.host}"
        return true
    }

    override fun migrate(address: PeerAddress): Boolean {
        done += "migrate ${address.host}"
        return true
    }

    override fun refreshRelayBinding() {
        done += "bind"
    }
}
