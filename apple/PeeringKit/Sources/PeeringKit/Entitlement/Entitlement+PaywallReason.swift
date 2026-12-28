import Foundation

extension Entitlement {
    /// What a paywall opens to say. Whoever opens it names the moment, and ``paywallReason(asked:)`` answers with the one that is true for this person.
    public enum PaywallReason: Sendable, Equatable {
        /// Nothing connects until something is bought. Named for what the store usually offers there.
        case trial
        /// The app works and relay time is metered; buying lifts the limit.
        case upgrade
        /// The store holds a purchase it cannot confirm, so restoring comes before buying.
        case restore
        case firstSession
        case runningLow(remaining: TimeInterval)
        case quotaExhausted

        public init(_ reason: SessionOfferPolicy.Reason) {
            switch reason {
            case .firstSession: self = .firstSession
            case .runningLow(let remaining): self = .runningLow(remaining: remaining)
            case .quotaExhausted: self = .quotaExhausted
            }
        }
    }

    /// The reason whose words are true for this person, whatever the caller opened the paywall for.
    public func paywallReason(asked: PaywallReason) -> PaywallReason {
        switch standing {
        case .mustBuy: return .trial
        case .unconfirmed: return .restore
        // Everything already works for them, so "nothing connects until you buy" would be false.
        case .free: return asked == .trial ? .upgrade : asked
        // The tour builds its last page before the store answers, and a purchase can land under an open sheet.
        case .loading, .paid: return asked
        }
    }
}
