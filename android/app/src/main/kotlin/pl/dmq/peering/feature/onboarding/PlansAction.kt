package pl.dmq.peering.feature.onboarding

/** What the tour's one button does: turn the page, leave the first run, or start buying the chosen plan. */
internal enum class PlansAction { Next, Finish, Buy }

/**
 * Free, or a store that offered nothing to buy, or a plan already owned, all end the first run: the page only asks
 * about money, it never holds the app back.
 */
internal fun plansAction(onPlans: Boolean, freeChosen: Boolean, entitled: Boolean, hasProducts: Boolean): PlansAction = when {
    !onPlans -> PlansAction.Next
    freeChosen || entitled || !hasProducts -> PlansAction.Finish
    else -> PlansAction.Buy
}

/** A purchase in flight blocks only a paid choice: a closed store sheet can leave it marked as running, and Free must still lead on. */
internal fun planButtonEnabled(isPurchasing: Boolean, choosesPaidPlan: Boolean): Boolean = !(isPurchasing && choosesPaidPlan)

/** A purchase that finishes after the person went back from the plans page must not end the first run under them. */
internal fun shouldFinishAfterPurchase(purchased: Boolean, pageAtStart: Int, pageNow: Int): Boolean = purchased && pageAtStart == pageNow
