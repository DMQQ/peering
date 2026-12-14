import Testing

@testable import PeeringKit

@Suite("The plans page button")
struct OnboardingPlanButtonTests {
    @Test("a purchase in flight blocks a paid choice only")
    func purchaseBlocksOnlyAPaidChoice() {
        #expect(!OnboardingPlanButton.isEnabled(isPurchasing: true, choosesPaidPlan: true))
        #expect(OnboardingPlanButton.isEnabled(isPurchasing: true, choosesPaidPlan: false))
        #expect(OnboardingPlanButton.isEnabled(isPurchasing: false, choosesPaidPlan: true))
        #expect(OnboardingPlanButton.isEnabled(isPurchasing: false, choosesPaidPlan: false))
    }

    @Test("a late purchase moves on only from the page it started on")
    func latePurchaseDoesNotAdvanceTwice() {
        #expect(OnboardingPlanButton.shouldAdvanceAfterPurchase(isPro: true, pageAtStart: 4, pageNow: 4))
        #expect(!OnboardingPlanButton.shouldAdvanceAfterPurchase(isPro: true, pageAtStart: 4, pageNow: 5))
        #expect(!OnboardingPlanButton.shouldAdvanceAfterPurchase(isPro: false, pageAtStart: 4, pageNow: 4))
    }
}
