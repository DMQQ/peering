import Foundation

/// Whether the plans page's main button can be pressed. A purchase in flight blocks only a paid choice: choosing Free must always lead on, since a closed App Store sheet can leave the purchase marked as running.
public enum OnboardingPlanButton {
    public static func isEnabled(isPurchasing: Bool, choosesPaidPlan: Bool) -> Bool {
        !(isPurchasing && choosesPaidPlan)
    }

    /// A purchase that finishes after the person chose Free and moved on must not move them on a second time.
    public static func shouldAdvanceAfterPurchase(isPro: Bool, pageAtStart: Int, pageNow: Int) -> Bool {
        isPro && pageAtStart == pageNow
    }
}
