package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.controller.ConnectTarget
import pl.dmq.peering.session.ports.PeerAddress

class PhoneNetworkTest {
    private val wifi = NetworkReading(isLocal = true, isVpn = false, addresses = listOf("192.168.1.20"))
    private val cellular = NetworkReading(isLocal = false, isVpn = false, addresses = listOf("10.20.30.40"))
    private val tailscale = NetworkReading(isLocal = false, isVpn = true, addresses = listOf("100.101.102.103"))
    private val plainVpn = NetworkReading(isLocal = false, isVpn = true, addresses = listOf("10.8.0.2"))

    @Test
    fun aPhoneWithOnlyCellularIsNotOnALocalNetwork() {
        assertFalse(PhoneNetwork.read(listOf(cellular), emptyList()).onLocalNetwork)
        assertTrue(PhoneNetwork.read(listOf(cellular, wifi), emptyList()).onLocalNetwork)
    }

    @Test
    fun aPhoneThatHasReportedNoNetworkYetIsTakenAsLocalSoTheRememberedLanAddressIsTried() {
        val subnet = Ipv4Subnet.of("172.20.10.1", 28)!!
        val phone = PhoneNetwork.read(emptyList(), listOf(subnet))

        assertTrue(phone.onLocalNetwork)
        assertEquals(listOf(subnet), phone.hotspotSubnets)
    }

    @Test
    fun aSecondWifiInterfaceIsNotATetheringInterface() {
        assertFalse(isTetheringInterface("wlan1"))
    }

    @Test
    fun aVpnOverWifiDoesNotMakeAPhoneLocalByItself() {
        val vpnOverWifi = NetworkReading(isLocal = true, isVpn = true, addresses = listOf("10.8.0.2"))
        assertFalse(PhoneNetwork.read(listOf(vpnOverWifi, cellular), emptyList()).onLocalNetwork)
    }

    @Test
    fun onlyAVpnHoldingATailscaleAddressPutsThePhoneOnATailnet() {
        assertTrue(PhoneNetwork.read(listOf(cellular, tailscale), emptyList()).onTailnet)
        assertFalse(PhoneNetwork.read(listOf(cellular, plainVpn), emptyList()).onTailnet)
        assertFalse(PhoneNetwork.read(listOf(wifi), emptyList()).onTailnet)
    }

    @Test
    fun tailscaleRangesAreRecognisedInBothFamilies() {
        assertTrue(TailnetRange.contains("100.64.0.1"))
        assertTrue(TailnetRange.contains("100.127.255.254"))
        assertFalse(TailnetRange.contains("100.128.0.1"))
        assertFalse(TailnetRange.contains("100.63.0.1"))
        assertTrue(TailnetRange.contains("fd7a:115c:a1e0::1234"))
        assertTrue(TailnetRange.contains("::ffff:100.100.1.1"))
        assertFalse(TailnetRange.contains("fe80::1"))
        assertFalse(TailnetRange.contains("not an address"))
    }

    @Test
    fun aRememberedAddressOnThePhonesOwnHotspotIsTheHotspotAddress() {
        val subnet = Ipv4Subnet.of("192.168.43.1", 24)!!
        val phone = PhoneNetwork(onLocalNetwork = false, onTailnet = false, hotspotSubnets = listOf(subnet))

        assertEquals(PeerAddress("192.168.43.77", 7000), phone.hotspotAddress(PeerAddress("192.168.43.77", 7000)))
        assertNull(phone.hotspotAddress(PeerAddress("192.168.1.9", 7000)))
        assertNull(phone.hotspotAddress(null))
    }

    @Test
    fun tetheringInterfacesAreToldFromWifiAndMobile() {
        assertTrue(isTetheringInterface("ap0"))
        assertTrue(isTetheringInterface("swlan0"))
        assertTrue(isTetheringInterface("rndis0"))
        assertFalse(isTetheringInterface("wlan0"))
        assertFalse(isTetheringInterface("rmnet_data1"))
    }

    @Test
    fun anUnknownNetworkDialsAsBeforeWithNoHotspotOrTailnet() {
        val target = pairedTarget("h1", null, PeerAddress("192.168.1.9", 7000), relayAllowed = true) as ConnectTarget.Paired

        assertTrue(target.phoneOnLocalNetwork)
        assertNull(target.hotspot)
        assertNull(target.tailnet)
    }

    @Test
    fun theTailnetAddressIsDialledOnlyWhileThePhoneIsOnATailnet() {
        val kept = PeerAddress("100.101.102.103", 7000)
        val away = PhoneNetwork(onLocalNetwork = false, onTailnet = false, hotspotSubnets = emptyList())
        val joined = away.copy(onTailnet = true)

        assertNull((pairedTarget("h1", null, null, true, away, kept) as ConnectTarget.Paired).tailnet)
        assertEquals(kept, (pairedTarget("h1", null, null, true, joined, kept) as ConnectTarget.Paired).tailnet)
    }

    @Test
    fun aPhoneSharingItsConnectionDialsTheHotspotAddressAsALocalRoute() {
        val phone = PhoneNetwork(false, false, listOf(Ipv4Subnet.of("172.20.10.1", 28)!!))
        val target = pairedTarget("h1", null, PeerAddress("172.20.10.2", 7000), false, phone) as ConnectTarget.Paired

        assertEquals(PeerAddress("172.20.10.2", 7000), target.hotspot)
        assertFalse(target.phoneOnLocalNetwork)
    }
}
