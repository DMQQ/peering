package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.ports.PeerAddress

class ConnectTargetsTest {
    private val home = PeerAddress("192.168.1.20", 47_800)
    private val cellular = PhoneNetwork(onLocalNetwork = false, onTailnet = false, hotspotSubnets = emptyList())

    private fun hasNoRoute(discovered: PeerAddress? = null, remembered: PeerAddress? = null, relayAllowed: Boolean = false, phone: PhoneNetwork = PhoneNetwork.Unknown) =
        pairedTarget("studio", discovered, remembered, relayAllowed, phone).hasNoRoute

    @Test
    fun aComputerIsWaitedForOnlyWhenNothingKnownCouldReachIt() {
        assertEquals("never seen here, relay off", true, hasNoRoute())
        assertEquals("its home address is no use on mobile data", true, hasNoRoute(remembered = home, phone = cellular))
        assertEquals("the relay can be asked", false, hasNoRoute(relayAllowed = true))
        assertEquals("listed now", false, hasNoRoute(discovered = home))
        assertEquals("seen here before", false, hasNoRoute(remembered = home))
    }
}
