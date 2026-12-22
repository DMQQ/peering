import Foundation
import PeeringKit
import StoreKit
import os

extension StoreManager {
    private nonisolated static let grandfatheredKey = "Peering.grandfathered"

    /// False until the store has answered, so a subscriber is never stopped by a slow launch.
    var requiresPurchase: Bool {
#if DEBUG
        // Free means "show me the paywall", even on a phone that had the app before it.
        if let planOverride { return planOverride == .free }
#endif
        return hasReadEntitlement && PurchaseRequirement.applies(hasPlan: activeTier != nil, isGrandfathered: isGrandfathered)
    }

    /// Decided once, on the first launch that asks: by then only an install from before the paywall has finished the tour.
    static func recordedGrandfathering(_ defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: grandfatheredKey) == nil {
            defaults.set(defaults.bool(forKey: PreferenceKeys.hasSeenWelcome), forKey: grandfatheredKey)
        }
        return defaults.bool(forKey: grandfatheredKey)
    }

    /// Survives a reinstall, which the recorded flag does not.
    static func downloadedBeforePaywall() async -> Bool {
        do {
            guard case .verified(let app) = try await AppTransaction.shared else { return false }
            return PurchaseRequirement.predatesPaywall(originalBuild: app.originalAppVersion, isProduction: app.environment == .production)
        } catch {
            storeLog.error("app transaction unavailable: \(error, privacy: .public)")
            return false
        }
    }

    /// Nil when the product has no free trial or this Apple Account has used it.
    static func freeTrialDays(of product: Product?) async -> Int? {
        guard let subscription = product?.subscription, let offer = subscription.introductoryOffer,
              offer.paymentMode == .freeTrial, await subscription.isEligibleForIntroOffer else { return nil }
        switch offer.period.unit {
        case .day: return offer.period.value
        case .week: return offer.period.value * 7
        default: return nil
        }
    }
}
