package pl.dmq.peering.billing

import pl.dmq.peering.session.relay.FreeTrial

data class PricePhase(val priceMicros: Long, val period: String, val displayPrice: String)

/** One way to subscribe as Play lists it. Play leaves out an offer the account is not eligible for. */
data class SubscriptionOffer(val token: String, val phases: List<PricePhase>)

/** The offer to buy: [displayPrice] is what recurs, [trialDays] is null without a free intro phase. */
data class ChosenOffer(val token: String, val displayPrice: String, val trialDays: Int?)

fun chooseOffer(offers: List<SubscriptionOffer>): ChosenOffer? {
    val offer = offers.firstOrNull { trialDaysOf(it) != null } ?: offers.firstOrNull() ?: return null
    val recurring = offer.phases.lastOrNull() ?: return null
    return ChosenOffer(offer.token, recurring.displayPrice, trialDaysOf(offer))
}

private fun trialDaysOf(offer: SubscriptionOffer): Int? =
    offer.phases.firstOrNull { it.priceMicros == 0L }?.let { FreeTrial.days(it.period) }
