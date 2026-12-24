package pl.dmq.peering.billing

import org.junit.Assert.assertEquals
import org.junit.Test

class SubscriptionOffersTest {
    private val paid = PricePhase(4_990_000, "P1M", "4.99")

    @Test
    fun theOfferWithAFreePhaseWinsAndShowsTheRecurringPrice() {
        val offers = listOf(
            SubscriptionOffer("plain", listOf(paid)),
            SubscriptionOffer("trial", listOf(PricePhase(0, "P1W", "Free"), paid)),
        )
        assertEquals(ChosenOffer("trial", "4.99", 7), chooseOffer(offers))
    }

    @Test
    fun withoutAFreePhaseThereIsNoTrial() {
        assertEquals(ChosenOffer("plain", "4.99", null), chooseOffer(listOf(SubscriptionOffer("plain", listOf(paid)))))
    }

    @Test
    fun noOfferGivesNothingToBuy() {
        assertEquals(null, chooseOffer(emptyList()))
    }
}
