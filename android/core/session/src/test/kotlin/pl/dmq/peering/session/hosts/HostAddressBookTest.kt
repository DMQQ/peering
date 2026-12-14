package pl.dmq.peering.session.hosts

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.PeerAddress

class HostAddressBookTest {
    private class MapStore : KeyValueStore {
        val values = HashMap<String, String>()
        override fun read(key: String) = values[key]
        override fun write(key: String, value: String) { values[key] = value }
    }

    private val store = MapStore()
    private val tailnet = RememberedLanAddresses.tailnet(store)
    private val hotspot = RememberedLanAddresses.hotspot(store)
    private val book = HostAddressBook(tailnet, hotspot)

    @Test
    fun aTailscaleAddressAndAHotspotAddressAreKeptApartFromTheOthersAnnounced() {
        book.record("host", listOf("192.168.1.20:51515", "100.64.0.7:51515", "172.20.10.2:51515"))

        assertEquals(PeerAddress("100.64.0.7", 51515), tailnet.addressOf("host"))
        assertEquals(PeerAddress("172.20.10.2", 51515), hotspot.addressOf("host"))
        assertNull(RememberedLanAddresses(store).addressOf("host"))
    }

    @Test
    fun aTailnetIpv4AddressIsKeptBeforeAnIpv6OneWhateverTheOrder() {
        book.record("host", listOf("fd7a:115c:a1e0::1:51515", "100.100.1.1:51515"))

        assertEquals(PeerAddress("100.100.1.1", 51515), tailnet.addressOf("host"))
    }

    @Test
    fun anAnnouncementWithoutAnAddressForANetworkForgetsWhatWasKeptForIt() {
        book.record("host", listOf("100.64.0.7:51515", "172.20.10.2:51515"))
        book.record("host", listOf("192.168.1.20:51515"))

        assertNull(tailnet.addressOf("host"))
        assertNull(hotspot.addressOf("host"))
    }

    @Test
    fun aMalformedEntryIsSkippedWithoutDiscardingTheOthers() {
        book.record("host", listOf("not an address", "100.64.0.7:0", "100.64.0.8:51515"))

        assertEquals(PeerAddress("100.64.0.8", 51515), tailnet.addressOf("host"))
    }

    @Test
    fun theRangesAreTheOnesTailscaleAndAHotspotHandOut() {
        assertTrue(HostAddressBook.isTailnet("100.127.255.1"))
        assertFalse(HostAddressBook.isTailnet("100.128.0.1"))
        assertFalse(HostAddressBook.isTailnet("192.168.1.1"))
        assertTrue(HostAddressBook.isHotspotClient("172.20.10.14"))
        assertFalse(HostAddressBook.isHotspotClient("172.20.10.1"))
        assertFalse(HostAddressBook.isHotspotClient("172.20.10.15"))
    }
}
