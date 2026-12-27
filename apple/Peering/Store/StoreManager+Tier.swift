import Foundation
import PeeringKit
import RemoteCore
import StoreKit

extension StoreManager {
    /// The tier the store proved, for the confirmation a purchase ends on. Not a gate: ask ``entitlement``.
    var boughtTier: Tier? { entitlement.provenPlan.map(Tier.init) }

    /// What there is to buy, in the order shown.
    /// `nonisolated`: constant strings should not inherit the store actor's isolation. Prices always come from the store, never written into the app.
    nonisolated enum Tier: String, CaseIterable, Identifiable {
        case relay
        case pro

        var id: String { rawValue }

        /// What the paywall offers. Relay is no longer sold; it stays a case so a subscription bought before still reads as a paid plan.
        static let sold: [Tier] = [.pro]

        var identifier: String {
            switch self {
            case .relay: return "relay"
            case .pro: return "pro"
            }
        }

        /// Two products per tier at the same level of one subscription group, so moving between periods is an upgrade or downgrade, not a second subscription.
        func productID(for period: BillingPeriod) -> String {
            "\(StoreManager.productIDStem).\(identifier).\(period.identifier)"
        }

        /// The highest tier present (`allCases` is cheapest first), so two entitlements meter as the dearer. Matched on the tier inside the identifier, because a table of whole ids dropped yearly subscribers to free.
        static func named(by productID: String) -> Tier? {
            let parts = productID.split(separator: ".")
            guard parts.count >= 2 else { return nil }
            return allCases.first { $0.identifier == String(parts[parts.count - 2]) }
        }

        static func best(of productIDs: Set<String>) -> Tier? {
            allCases.last { tier in
                productIDs.contains { named(by: $0) == tier }
            }
        }

        var paidPlan: Entitlement.PaidPlan {
            switch self {
            case .relay: return .relay
            case .pro: return .pro
            }
        }

        init(_ plan: Entitlement.PaidPlan) {
            switch plan {
            case .relay: self = .relay
            case .pro: self = .pro
            }
        }

        var name: String {
            switch self {
            case .relay: return String(localized: "Relay")
            case .pro: return String(localized: "Pro")
            }
        }

        var tagline: String {
            switch self {
            case .relay: return String(localized: "Unlimited relay, on every Mac you own.")
            case .pro: return String(localized: "Unlimited time away from your own network.")
            }
        }

        var features: [String] {
            [
                String(localized: "Unlimited time away from your own network, relayed or direct"),
                String(localized: "The sharpest picture over the relay"),
            ]
        }

        var isRecommended: Bool { self == .pro }
    }
}
