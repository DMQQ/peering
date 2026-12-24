package pl.dmq.peering.feature.paywall

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.session.relay.FreeTrial

/** A string and what goes into it, decided without a screen. */
data class PaywallText(@StringRes val id: Int, val args: List<Any> = emptyList()) {
    @Composable
    fun resolve(): String = stringResource(id, *args.toTypedArray())
}

fun paywallTitle(reason: PaywallReason, trialDays: Int?): PaywallText = when (reason) {
    PaywallReason.Trial -> trialDays?.let { PaywallText(R.string.gate_try_free, listOf(it)) } ?: PaywallText(R.string.gate_unlock)
    PaywallReason.Upgrade -> PaywallText(R.string.paywall_title_upgrade)
    PaywallReason.RelayTimeSpent -> PaywallText(R.string.paywall_title_spent)
    PaywallReason.FirstSession -> PaywallText(R.string.gate_first_session_title)
    is PaywallReason.RunningLow -> PaywallText(R.string.paywall_title_low)
}

/** The sentence under the title. The two that name an amount of time are worded by the screen. */
fun paywallDetail(reason: PaywallReason, trialDays: Int?): PaywallText = when (reason) {
    PaywallReason.Trial -> trialDetail(trialDays)
    PaywallReason.FirstSession -> PaywallText(R.string.gate_first_session_detail)
    PaywallReason.RelayTimeSpent -> PaywallText(R.string.paywall_detail_spent)
    PaywallReason.Upgrade -> PaywallText(R.string.paywall_detail_upgrade)
    is PaywallReason.RunningLow -> PaywallText(R.string.paywall_detail_low)
}

private fun trialDetail(trialDays: Int?): PaywallText {
    if (trialDays == null) return PaywallText(R.string.gate_detail_choose)
    val day = FreeTrial.reminderDay(trialDays) ?: return PaywallText(R.string.gate_detail_trial)
    return PaywallText(R.string.gate_detail_reminder, listOf(trialDays, day))
}

fun buyTitle(product: PaywallProduct): PaywallText = when (product.offer) {
    PlanOffer.MONTHLY -> product.freeTrialDays?.let { PaywallText(R.string.gate_start_trial, listOf(it)) }
        ?: PaywallText(R.string.plan_button_monthly, listOf(product.displayPrice))
    PlanOffer.LIFETIME -> PaywallText(R.string.plan_button_lifetime, listOf(product.displayPrice))
}

/** What the button commits to, read before it is pressed. */
fun renewalLine(product: PaywallProduct): PaywallText = when {
    product.offer == PlanOffer.LIFETIME -> PaywallText(R.string.gate_one_payment)
    product.freeTrialDays != null -> PaywallText(R.string.gate_then_monthly, listOf(product.displayPrice))
    else -> PaywallText(R.string.gate_renews)
}
