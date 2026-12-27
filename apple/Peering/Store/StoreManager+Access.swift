import Foundation
import PeeringKit
import StoreKit
import os

extension StoreManager {
    private nonisolated static let grandfatheredKey = "Peering.grandfathered"

    /// Decided once, on the first launch that asks: by then only an install from before the paywall has finished the tour.
    /// `loading` otherwise, until ``start()`` has asked the App Store, so someone who reinstalled is not stopped while it answers.
    static func recordedInstallReading(_ defaults: UserDefaults = .standard) -> Entitlement.InstallReading {
        if defaults.object(forKey: grandfatheredKey) == nil {
            defaults.set(defaults.bool(forKey: PreferenceKeys.hasSeenWelcome), forKey: grandfatheredKey)
        }
        return defaults.bool(forKey: grandfatheredKey) ? .predatesPaywall : .loading
    }

    /// Survives a reinstall, which the recorded flag does not.
    static func downloadedInstallReading() async -> Entitlement.InstallReading {
        do {
            guard case .verified(let app) = try await AppTransaction.shared else { return .lookupFailed }
            let isEarlier = PurchaseRequirement.predatesPaywall(originalBuild: app.originalAppVersion, isProduction: app.environment == .production)
            return isEarlier ? .predatesPaywall : .arrivedAfterPaywall
        } catch {
            storeLog.error("app transaction unavailable: \(error, privacy: .public)")
            return .lookupFailed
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
