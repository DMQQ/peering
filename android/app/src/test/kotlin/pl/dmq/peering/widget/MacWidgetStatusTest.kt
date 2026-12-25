package pl.dmq.peering.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class MacWidgetStatusTest {
    private val mac = KnownComputer("a", "Desk", lastConnectedAtMillis = 10, reported = MacReported.LOCKED, reportedAtMillis = 20)

    @Test
    fun whatIsOpenNowOutranksWhatWasStored() {
        assertEquals(MacWidgetStatus.InUse, MacWidgetStatus.of(mac, openIds = setOf("a"), activeId = "a"))
        assertEquals(MacWidgetStatus.Connected, MacWidgetStatus.of(mac, openIds = setOf("a"), activeId = "b"))
    }

    @Test
    fun aReportOutranksTheLastConnection() {
        assertEquals(MacWidgetStatus.Locked(20), MacWidgetStatus.of(mac, emptySet(), null))
        assertEquals(MacWidgetStatus.Offline(20), MacWidgetStatus.of(mac.copy(reported = MacReported.OFFLINE), emptySet(), null))
    }

    @Test
    fun withNoReportItSaysWhenItWasLastConnectedOrThatItNeverWas() {
        val online = mac.copy(reported = MacReported.ONLINE)
        assertEquals(MacWidgetStatus.LastConnected(10), MacWidgetStatus.of(online, emptySet(), null))
        assertEquals(MacWidgetStatus.NeverConnected, MacWidgetStatus.of(KnownComputer("b", "New"), emptySet(), null))
    }

    @Test
    fun theRelayReachingALockedMacDoesNotUnlockIt() {
        assertNull(MacReport.merge(MacReported.LOCKED, MacReported.ONLINE, ReportSource.RELAY_PRESENCE))
        assertEquals(MacReported.ONLINE, MacReport.merge(MacReported.LOCKED, MacReported.ONLINE, ReportSource.SESSION))
        assertEquals(MacReported.OFFLINE, MacReport.merge(MacReported.LOCKED, MacReported.OFFLINE, ReportSource.RELAY_PRESENCE))
    }

    @Test
    fun aRepeatedReportChangesNothing() {
        assertNull(MacReport.merge(MacReported.OFFLINE, MacReported.OFFLINE, ReportSource.RELAY_PRESENCE))
    }

    @Test
    fun theReportAndLastConnectionSurviveStorage() {
        val snapshot = QuickConnectSnapshot(listOf(mac), connectedId = "a", openIds = setOf("a"))

        assertEquals(snapshot, WidgetCodec.decodeQuickConnect(WidgetCodec.encode(snapshot)))
    }

    @Test
    fun theMacUsedLastComesFirst() {
        val macs = listOf(KnownComputer("never", "N"), KnownComputer("old", "O", 1), KnownComputer("new", "W", 9))

        assertEquals(listOf("new", "old", "never"), MacReport.ordered(macs).map { it.id })
    }
}
