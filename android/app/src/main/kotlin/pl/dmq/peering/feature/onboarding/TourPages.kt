package pl.dmq.peering.feature.onboarding

/** The first-run tour's pages after the landing: its [steps], then the paywall for someone who owes it. */
internal class TourPages(steps: Int, owesPaywall: Boolean, reachedPaywall: Boolean, hasBought: Boolean) {
    /** Buying is what stops the paywall being owed, so without [reachedPaywall] the page vanished under the person who had just paid, taking the thank-you and the way out with it. */
    private val endsOnPaywall = owesPaywall || (reachedPaywall && hasBought)

    val count: Int = steps + if (endsOnPaywall) 1 else 0

    fun isPaywall(index: Int): Boolean = endsOnPaywall && index == count - 1

    fun isLast(index: Int): Boolean = index >= count - 1
}
