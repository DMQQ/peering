package pl.dmq.peering.session.testing

import pl.dmq.peering.session.ports.PinStore

/** An in-memory pin store. [writesSucceed] false makes every write report failure; [isUnreadable] true hides the pins and refuses writes. */
class FakePinStore(initial: Map<String, ByteArray> = emptyMap()) : PinStore {
    private val pins = initial.toMutableMap()

    var writesSucceed = true

    override var isUnreadable = false

    override fun pin(hostId: String): ByteArray? = if (isUnreadable) null else pins[hostId]

    override fun hostIds(): List<String> = if (isUnreadable) emptyList() else pins.keys.toList()

    override fun record(hostId: String, key: ByteArray): Boolean {
        if (!writesSucceed || isUnreadable) return false
        pins[hostId] = key.copyOf()
        return true
    }

    override fun remove(hostId: String): Boolean {
        if (!writesSucceed || isUnreadable) return false
        pins.remove(hostId)
        return true
    }
}
