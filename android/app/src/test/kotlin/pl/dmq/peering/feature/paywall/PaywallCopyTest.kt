package pl.dmq.peering.feature.paywall

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.R

class PaywallCopyTest {
    @Test
    fun theTrialReasonNamesTheDaysWhenThereAreSome() {
        assertEquals(PaywallText(R.string.gate_try_free, listOf(7)), paywallTitle(PaywallReason.Trial, 7))
        assertEquals(PaywallText(R.string.gate_unlock), paywallTitle(PaywallReason.Trial, null))
    }

    @Test
    fun theTrialSubtitlePromisesAReminderOnlyWhenOneWillCome() {
        assertEquals(PaywallText(R.string.gate_detail_reminder, listOf(7, 5)), paywallDetail(PaywallReason.Trial, 7))
        assertEquals(PaywallText(R.string.gate_detail_trial), paywallDetail(PaywallReason.Trial, 2))
        assertEquals(PaywallText(R.string.gate_detail_choose), paywallDetail(PaywallReason.Trial, null))
    }

    @Test
    fun theButtonSaysWhatItBuys() {
        val monthly = PaywallProduct(PlanOffer.MONTHLY, "m", "4.99", freeTrialDays = 7)
        assertEquals(PaywallText(R.string.gate_start_trial, listOf(7)), buyTitle(monthly))
        assertEquals(PaywallText(R.string.plan_button_monthly, listOf("4.99")), buyTitle(monthly.copy(freeTrialDays = null)))
        assertEquals(PaywallText(R.string.plan_button_lifetime, listOf("49")), buyTitle(PaywallProduct(PlanOffer.LIFETIME, "l", "49")))
    }

    @Test
    fun theRenewalLineFollowsTheChosenPlan() {
        val monthly = PaywallProduct(PlanOffer.MONTHLY, "m", "4.99", freeTrialDays = 7)
        assertEquals(PaywallText(R.string.gate_then_monthly, listOf("4.99")), renewalLine(monthly))
        assertEquals(PaywallText(R.string.gate_renews), renewalLine(monthly.copy(freeTrialDays = null)))
        assertEquals(PaywallText(R.string.gate_one_payment), renewalLine(PaywallProduct(PlanOffer.LIFETIME, "l", "49")))
    }
}
