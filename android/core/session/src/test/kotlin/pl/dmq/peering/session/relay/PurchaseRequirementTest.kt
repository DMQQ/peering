package pl.dmq.peering.session.relay

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PurchaseRequirementTest {
    @Test
    fun nothingIsRequiredBeforeTheStoreHasAnswered() {
        assertFalse(PurchaseRequirement.applies(hasPlan = null))
    }

    @Test
    fun aPurchaseIsRequiredWithoutAPlanOnly() {
        assertTrue(PurchaseRequirement.applies(hasPlan = false))
        assertFalse(PurchaseRequirement.applies(hasPlan = true))
    }

    @Test
    fun trialDaysReadDaysAndWeeks() {
        assertEquals(7, FreeTrial.days("P7D"))
        assertEquals(7, FreeTrial.days("P1W"))
        assertEquals(10, FreeTrial.days("P1W3D"))
        assertEquals(null, FreeTrial.days("P1M"))
        assertEquals(null, FreeTrial.days("nonsense"))
    }

    @Test
    fun theReminderComesTwoDaysAheadAndNotForShortTrials() {
        assertEquals(5, FreeTrial.reminderDay(7))
        assertEquals(1, FreeTrial.reminderDay(3))
        assertEquals(null, FreeTrial.reminderDay(2))
        assertEquals(1_000L + 5 * 86_400_000L, FreeTrial.reminderAtMillis(1_000L, 7))
        assertEquals(null, FreeTrial.reminderAtMillis(1_000L, 2))
    }
}
