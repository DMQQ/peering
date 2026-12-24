package pl.dmq.peering.ui.wiring

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.feature.paywall.PaywallReason

class ConnectGateTest {
    @Test
    fun aClosedGateStartsNothingAndAsksForThePaywall() {
        var dialled = 0
        val gate = ConnectGate { true }
        assertEquals(null, gate.dial { ++dialled })
        assertEquals(0, dialled)
        assertEquals(PaywallReason.Trial, gate.paywall.value)
    }

    @Test
    fun anOpenGateConnects() {
        val gate = ConnectGate { false }
        assertEquals("session", gate.dial { "session" })
        assertEquals(null, gate.paywall.value)
    }
}
