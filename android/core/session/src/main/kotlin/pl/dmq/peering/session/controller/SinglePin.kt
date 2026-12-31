package pl.dmq.peering.session.controller

import pl.dmq.peering.session.ports.PinStore

/** The pin of one host, held for one connection. It takes nothing else, so that connection cannot pair. */
internal class SinglePin(private val hostId: String, private val key: ByteArray) : PinStore {
    override val isUnreadable: Boolean get() = false

    override fun pin(hostId: String): ByteArray? = key.takeIf { hostId == this.hostId }

    override fun record(hostId: String, key: ByteArray): Boolean = false

    override fun hostIds(): List<String> = listOf(hostId)

    override fun remove(hostId: String): Boolean = false
}
