package pl.dmq.peering.feature.paywall

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.relay.PlanStanding

class PaywallReasonTest {
    private val everyReason = listOf(
        PaywallReason.Trial,
        PaywallReason.Upgrade,
        PaywallReason.FirstSession,
        PaywallReason.RunningLow(remainingSeconds = 240),
        PaywallReason.RelayTimeSpent,
    )

    @Test
    fun someoneWhoMustBuyIsNeverToldAboutAFreeTier() {
        assertEquals(everyReason.map { PaywallReason.Trial }, everyReason.map { it.trueFor(PlanStanding.NONE) })
    }

    /** The tour builds its last page before the store answers, and a purchase can land under an open sheet. */
    @Test
    fun theWordsStayAsAskedWhileTheStoreIsSilentAndAfterAPurchase() {
        assertEquals(everyReason, everyReason.map { it.trueFor(PlanStanding.UNKNOWN) })
        assertEquals(everyReason, everyReason.map { it.trueFor(PlanStanding.PAID) })
    }
}
