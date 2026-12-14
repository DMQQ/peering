package pl.dmq.peering.session.hosts

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.PeerAddress

class RememberedAddressesTest {
    private class MapStore : KeyValueStore {
        val values = HashMap<String, String>()
        override fun read(key: String) = values[key]
        override fun write(key: String, value: String) { values[key] = value }
    }

    private val store = MapStore()

    @Test
    fun aLocalAddressAndATailnetAddressForTheSameHostAreKeptApart() {
        val local = RememberedLanAddresses(store)
        val tailnet = RememberedLanAddresses.tailnet(store)
        local.remember("host", PeerAddress("192.168.1.20", 51515))
        tailnet.remember("host", PeerAddress("100.64.0.7", 51515))

        assertEquals(PeerAddress("192.168.1.20", 51515), local.addressOf("host"))
        assertEquals(PeerAddress("100.64.0.7", 51515), tailnet.addressOf("host"))
    }

    @Test
    fun aHostNeverReachedOnATailnetHasNoTailnetAddress() {
        RememberedLanAddresses(store).remember("host", PeerAddress("192.168.1.20", 51515))

        assertNull(RememberedLanAddresses.tailnet(store).addressOf("host"))
    }
}
