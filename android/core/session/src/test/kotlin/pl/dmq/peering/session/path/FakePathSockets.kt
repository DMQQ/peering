package pl.dmq.peering.session.path

import pl.dmq.peering.session.ports.EchoReply
import pl.dmq.peering.session.ports.PathInUse
import pl.dmq.peering.session.ports.PathSockets
import pl.dmq.peering.session.ports.PeerAddress

internal class FakePathSockets(override val relay: PeerAddress? = RELAY) : PathSockets {
    override var silence: Double? = null
    override var spareIds = 0
    override var pathInUse: PathInUse? = null
    val replies = mutableListOf<EchoReply>()
    val sent = mutableListOf<String>()
    var refusesProbes = false
    var refusesMoves = false
    val validated = mutableSetOf<PeerAddress>()

    override fun echo(address: PeerAddress) {
        sent += "echo ${address.host}"
    }

    override fun takeEchoReplies(): List<EchoReply> = replies.toList().also { replies.clear() }

    override fun knock(address: PeerAddress) {
        sent += "knock ${address.host}"
    }

    override fun isValidated(address: PeerAddress) = address in validated

    override fun probe(address: PeerAddress): Boolean {
        sent += "probe ${address.host}"
        return !refusesProbes
    }

    override fun migrate(address: PeerAddress): Boolean {
        sent += "migrate ${address.host}"
        return !refusesMoves
    }

    override fun refreshRelayBinding() {
        sent += "bind"
    }
}
