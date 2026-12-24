package pl.dmq.peering.ui.nav

import org.junit.Assert.assertSame
import org.junit.Test

class ScreenRegistryTest {
    @Test
    fun eachDestinationShowsTheSlotRegisteredForIt() {
        val connect: ScreenSlot = {}
        val servers: ScreenSlot = {}
        val settings: ScreenSlot = {}
        ScreenRegistry.connect = connect
        ScreenRegistry.servers = servers
        ScreenRegistry.settings = settings
        assertSame(connect, ScreenRegistry.slotFor(PeeringDestination.Connect))
        assertSame(servers, ScreenRegistry.slotFor(PeeringDestination.Servers))
        assertSame(settings, ScreenRegistry.slotFor(PeeringDestination.Settings))
    }
}
