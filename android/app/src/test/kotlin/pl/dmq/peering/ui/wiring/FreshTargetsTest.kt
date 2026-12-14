package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test
import pl.dmq.peering.session.controller.ConnectTarget
import pl.dmq.peering.session.hosts.RememberedLanAddresses
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.session.ports.PeerAddress

class FreshTargetsTest {
    private class MapStore : KeyValueStore {
        val values = HashMap<String, String>()
        override fun read(key: String) = values[key]
        override fun write(key: String, value: String) { values[key] = value }
    }

    private val store = MapStore()
    private val lan = RememberedLanAddresses(store)
    private val tailnet = RememberedLanAddresses.tailnet(store)
    private var phone = PhoneNetwork.Unknown
    private var seen: PeerAddress? = null
    private val hotspot = RememberedLanAddresses.hotspot(store)
    private val fresh = FreshTargets({ seen }, lan, tailnet, hotspot) { phone }
    private val tailnetAddress = PeerAddress("100.64.0.7", 51515)

    private fun began() = ConnectTarget.Paired("host", null, null, relayAllowed = true)

    @Test
    fun aReconnectAfterWifiToCellularReadsTheNetworkItIsOnNow() {
        tailnet.remember("host", tailnetAddress)
        val onWifi = fresh.refresh(began()) as ConnectTarget.Paired
        assertEquals(true, onWifi.phoneOnLocalNetwork)
        assertNull(onWifi.tailnet)

        phone = PhoneNetwork(onLocalNetwork = false, onTailnet = true, hotspotSubnets = emptyList())
        val onCellular = fresh.refresh(began()) as ConnectTarget.Paired

        assertEquals(false, onCellular.phoneOnLocalNetwork)
        assertEquals(tailnetAddress, onCellular.tailnet)
    }

    @Test
    fun addressesLearnedSinceTheSessionBeganAreUsed() {
        seen = PeerAddress("192.168.1.20", 51515)
        lan.remember("host", PeerAddress("192.168.1.20", 51515))

        val target = fresh.refresh(began()) as ConnectTarget.Paired

        assertEquals(seen, target.discovered)
        assertEquals(seen, target.remembered)
    }

    @Test
    fun aTargetThatIsNotPairedIsLeftAlone() {
        val lanTarget = ConnectTarget.Lan(PeerAddress("192.168.1.9", 51515))

        assertSame(lanTarget, fresh.refresh(lanTarget))
    }

    @Test
    fun aHotspotAddressTheMacAnnouncedIsDialledWhenThePhoneIsTheHotspot() {
        val announced = PeerAddress("172.20.10.2", 51515)
        hotspot.remember("host", announced)
        phone = PhoneNetwork(onLocalNetwork = false, onTailnet = false, hotspotSubnets = listOfNotNull(Ipv4Subnet.of("172.20.10.1", 28)))

        val target = fresh.refresh(began()) as ConnectTarget.Paired

        assertEquals(announced, target.hotspot)
    }

    @Test
    fun aRelayChosenForTheSessionStaysTheRelayOnARedialEvenWithALanAddressKnown() {
        lan.remember("host", PeerAddress("192.168.1.9", 51515))
        seen = PeerAddress("192.168.1.9", 51515)
        val chosen = ConnectTarget.Paired("host", null, null, relayAllowed = true, relayChosen = true)

        assertSame(chosen, fresh.refresh(chosen))
    }
}
