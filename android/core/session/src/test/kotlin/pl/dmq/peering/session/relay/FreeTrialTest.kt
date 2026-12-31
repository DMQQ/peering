package pl.dmq.peering.session.relay

import org.junit.Assert.assertEquals
import org.junit.Test

class FreeTrialTest {
    @Test
    fun trialDaysReadDaysAndWeeks() {
        assertEquals(7, FreeTrial.days("P7D"))
        assertEquals(7, FreeTrial.days("P1W"))
        assertEquals(10, FreeTrial.days("P1W3D"))
        assertEquals(null, FreeTrial.days("P1M"))
        assertEquals(null, FreeTrial.days("nonsense"))
    }
}
