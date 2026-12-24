package pl.dmq.peering.feature.connect

import org.junit.Assert.assertEquals
import org.junit.Test

class MacDetailTest {
    private fun detail(
        status: HostStatus = HostStatus.Unknown,
        route: HostRoute = HostRoute.None,
        sharesName: Boolean = false,
        facts: MacFacts = MacFacts(),
        registered: Boolean? = null,
        reachable: Boolean? = null,
    ) = MacDetail.of(HostRow("abcdef0123", "Mac", status, route), sharesName, facts, registered, reachable)

    @Test
    fun aSharedNameShowsTheStartOfTheIdBeforeAnythingElse() {
        assertEquals(MacDetail.SharedName("abcdef01"), detail(HostStatus.Connected, HostRoute.Local, sharesName = true))
    }

    @Test
    fun theOpenComputerSaysHowItIsReached() {
        assertEquals(MacDetail.Open(overLan = true), detail(HostStatus.Connected, HostRoute.Local))
        assertEquals(MacDetail.Open(overLan = false), detail(HostStatus.Connected, HostRoute.Relay))
    }

    @Test
    fun aReachableComputerSaysWhere() {
        assertEquals(MacDetail.Nearby, detail(HostStatus.Online, HostRoute.Local))
        assertEquals(MacDetail.Online, detail(HostStatus.Online, HostRoute.Relay))
    }

    @Test
    fun anUnreachableComputerSaysWhatIsKnown() {
        val used = MacFacts(lastUsedMillis = 5)
        assertEquals(MacDetail.NotReachable(5), detail(facts = used, registered = false, reachable = true))
        assertEquals(MacDetail.RelayUnavailable, detail(facts = used, reachable = false))
        assertEquals(MacDetail.LastUsed(5), detail(facts = used))
        assertEquals(MacDetail.WillTryRelay, detail())
        assertEquals(MacDetail.LanOnly, detail(facts = MacFacts(allowsRelay = false)))
    }
}
