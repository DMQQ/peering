package pl.dmq.peering.feature.onboarding

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TourPagesTest {
    @Test
    fun someoneWhoBuysOnThePaywallStaysOnIt() {
        val pages = TourPages(steps = 6, owesPaywall = false, reachedPaywall = true, hasBought = true)
        assertTrue(pages.isPaywall(6))
        assertTrue(pages.isLast(6))
    }

    @Test
    fun aSubscriberTheStoreRecognisesBeforeTheEndIsNeverShownThePaywall() {
        val pages = TourPages(steps = 6, owesPaywall = false, reachedPaywall = false, hasBought = true)
        assertFalse(pages.isPaywall(5))
        assertFalse(pages.isPaywall(6))
        assertTrue(pages.isLast(5))
    }

    /** The paywall has no way past it, so someone who turns out not to owe it cannot be left there. */
    @Test
    fun someoneFoundToOweNothingWhileOnThePaywallIsLetOutByTheNextTap() {
        val pages = TourPages(steps = 6, owesPaywall = false, reachedPaywall = true, hasBought = false)
        assertFalse(pages.isPaywall(6))
        assertTrue(pages.isLast(6))
    }

    @Test
    fun someoneWhoOwesItGetsThePaywallAfterTheLastStep() {
        val pages = TourPages(steps = 6, owesPaywall = true, reachedPaywall = false, hasBought = false)
        assertFalse(pages.isLast(5))
        assertTrue(pages.isPaywall(6))
        assertTrue(pages.isLast(6))
    }
}
