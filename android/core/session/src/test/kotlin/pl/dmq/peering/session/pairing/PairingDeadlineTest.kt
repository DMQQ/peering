package pl.dmq.peering.session.pairing

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PairingDeadlineTest {
    @Test
    fun aWaitingPairingIsHeldForThreeMinutes() {
        val deadline = PairingDeadline.starting(1_000)
        assertEquals("3:00", PairingDeadline.remaining(deadline, 1_000))
        assertEquals("0:09", PairingDeadline.remaining(deadline, 172_000))
    }

    @Test
    fun enteringTheCodeLeavesTwoMinutesForTheApproval() {
        assertEquals(130_000, PairingDeadline.afterEntry(PairingDeadline.starting(0), 10_000))
    }

    @Test
    fun enteringItLateKeepsTheEarlierDeadline() {
        assertEquals(180_000, PairingDeadline.afterEntry(180_000, 170_000))
    }

    @Test
    fun nothingIsCountedOnceItHasPassed() {
        assertEquals("0:01", PairingDeadline.remaining(2_000, 1_500))
        assertNull(PairingDeadline.remaining(2_000, 2_000))
    }
}
