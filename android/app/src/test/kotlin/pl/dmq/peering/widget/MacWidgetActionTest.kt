package pl.dmq.peering.widget

import org.junit.Assert.assertEquals
import org.junit.Test

class MacWidgetActionTest {
    @Test
    fun eachStatusOffersItsOwnAction() {
        assertEquals(MacWidgetAction.OPEN, MacWidgetAction.of(MacWidgetStatus.InUse))
        assertEquals(MacWidgetAction.OPEN, MacWidgetAction.of(MacWidgetStatus.Connected))
        assertEquals(MacWidgetAction.UNLOCK, MacWidgetAction.of(MacWidgetStatus.Locked(null)))
        assertEquals(MacWidgetAction.WAKE, MacWidgetAction.of(MacWidgetStatus.Offline(null)))
        assertEquals(MacWidgetAction.CONNECT, MacWidgetAction.of(MacWidgetStatus.LastConnected(1)))
        assertEquals(MacWidgetAction.CONNECT, MacWidgetAction.of(MacWidgetStatus.NeverConnected))
    }

    @Test
    fun unlockAndWakeLinksNameTheirMacAndReadBack() {
        assertEquals("peering://unlock?host=a+b", MacWidgetAction.UNLOCK.link("a b"))
        assertEquals(WidgetLink.Unlock("a b"), WidgetLink.parse(MacWidgetAction.UNLOCK.link("a b")))
        assertEquals("peering://wake?host=m", MacWidgetAction.WAKE.link("m"))
        assertEquals(WidgetLink.Wake("m"), WidgetLink.parse("peering://wake?host=m"))
        assertEquals(WidgetLink.Connect("m"), WidgetLink.parse(MacWidgetAction.OPEN.link("m")))
    }

    @Test
    fun unlockAndWakeWithoutAMacAreNothing() {
        assertEquals(null, WidgetLink.parse("peering://unlock"))
        assertEquals(null, WidgetLink.parse("peering://wake?host="))
    }
}
