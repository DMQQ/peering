package pl.dmq.peering.session.relay

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PlanStandingTest {
    /** A subscriber whose store is slow or unreachable is not stopped, sold to or metered. */
    @Test
    fun nothingIsAskedOfAnyoneBeforeTheStoreHasAnswered() {
        assertFalse(PlanStanding.UNKNOWN.mustBuy)
        assertFalse(PlanStanding.UNKNOWN.isRelayLimited)
    }

    @Test
    fun anAnswerOfNoPlanIsGatedAndMetered() {
        assertTrue(PlanStanding.of(hasPlan = false).mustBuy)
        assertTrue(PlanStanding.of(hasPlan = false).isRelayLimited)
        assertFalse(PlanStanding.of(hasPlan = true).mustBuy)
        assertFalse(PlanStanding.of(hasPlan = true).isRelayLimited)
    }

    @Test
    fun aDeveloperOverrideIsTakenBeforeTheStore() {
        assertEquals(PlanStanding.PAID, PlanStanding.of(override = true, store = PlanStanding.NONE))
        assertEquals(PlanStanding.NONE, PlanStanding.of(override = false, store = PlanStanding.UNKNOWN))
        assertEquals(PlanStanding.UNKNOWN, PlanStanding.of(override = null, store = PlanStanding.UNKNOWN))
    }
}
