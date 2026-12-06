import Foundation

/// How often a plan is billed. Every tier is sold both ways so the paywall compares plans, not periods; monthly is roughly eight months to the year.
nonisolated enum BillingPeriod: String, CaseIterable, Identifiable, Sendable {
    case monthly
    case yearly

    var id: String { rawValue }

    /// `year`, not `yearly`: the store identifiers already use it and cannot be edited.
    var identifier: String {
        switch self {
        case .monthly: return "monthly"
        case .yearly: return "year"
        }
    }

    var name: String {
        switch self {
        case .monthly: return "month"
        case .yearly: return "year"
        }
    }

    var shortName: String {
        switch self {
        case .monthly: return "mo"
        case .yearly: return "yr"
        }
    }

    var storeName: String {
        switch self {
        case .monthly: return "monthly"
        case .yearly: return "yearly"
        }
    }
}
