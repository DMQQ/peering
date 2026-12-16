package pl.dmq.peering.feature.onboarding

import org.junit.Assert.assertEquals
import org.junit.Test

class PlansActionTest {
    @Test
    fun beforeThePlansPageTheButtonTurnsThePage() {
        assertEquals(PlansAction.Next, plansAction(onPlans = false, freeChosen = true, entitled = true, hasProducts = true))
    }

    @Test
    fun choosingFreeLeavesTheFirstRunEvenWithPlansOnOffer() {
        assertEquals(PlansAction.Finish, plansAction(onPlans = true, freeChosen = true, entitled = false, hasProducts = true))
    }

    @Test
    fun aPaidPlanStartsABuyOnlyWhenOneIsChosenAndOffered() {
        assertEquals(PlansAction.Buy, plansAction(onPlans = true, freeChosen = false, entitled = false, hasProducts = true))
    }

    @Test
    fun withNothingToBuyOrAlreadyOwningThePageJustFinishes() {
        assertEquals(PlansAction.Finish, plansAction(onPlans = true, freeChosen = false, entitled = false, hasProducts = false))
        assertEquals(PlansAction.Finish, plansAction(onPlans = true, freeChosen = false, entitled = true, hasProducts = true))
    }

    @Test
    fun aPurchaseInFlightBlocksOnlyAPaidChoice() {
        assertEquals(false, planButtonEnabled(isPurchasing = true, choosesPaidPlan = true))
        assertEquals(true, planButtonEnabled(isPurchasing = true, choosesPaidPlan = false))
        assertEquals(true, planButtonEnabled(isPurchasing = false, choosesPaidPlan = true))
    }

    @Test
    fun aLatePurchaseDoesNotFinishWhenThePersonMovedOn() {
        assertEquals(true, shouldFinishAfterPurchase(purchased = true, pageAtStart = 8, pageNow = 8))
        assertEquals(false, shouldFinishAfterPurchase(purchased = true, pageAtStart = 8, pageNow = 7))
        assertEquals(false, shouldFinishAfterPurchase(purchased = false, pageAtStart = 8, pageNow = 8))
    }
}
