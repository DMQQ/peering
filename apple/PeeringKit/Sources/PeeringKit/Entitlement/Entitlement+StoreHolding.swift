import Foundation

extension Entitlement {
    /// One entry of what the App Store lists for this Apple Account.
    public struct HeldPurchase: Sendable, Equatable {
        /// `nil` for a product this build does not know.
        public var plan: PaidPlan?
        public var isLifetime: Bool
        public var isVerified: Bool
        /// Refunded, or taken back by the App Store.
        public var isRevoked: Bool
        /// The signed transaction, which the relay checks for itself.
        public var receipt: String

        public init(plan: PaidPlan?, isLifetime: Bool, isVerified: Bool, isRevoked: Bool, receipt: String) {
            self.plan = plan
            self.isLifetime = isLifetime
            self.isVerified = isVerified
            self.isRevoked = isRevoked
            self.receipt = receipt
        }

        public var isLive: Bool { plan != nil && isVerified && !isRevoked }
    }

    /// The App Store's whole answer read as one plan and the receipt that proves it.
    public struct StoreHolding: Sendable, Equatable {
        public let reading: StoreReading
        /// A receipt belongs to one transaction, so this is the stated plan's and no other.
        public let receipt: String?

        public init(_ purchases: [HeldPurchase]) {
            let live = purchases.filter(\.isLive)
            // The dearest, not the first: someone who moved up holds two, and stating the cheaper one meters a subscriber.
            guard let plan = PaidPlan.allCases.last(where: { plan in live.contains { $0.plan == plan } }) else {
                // A refund is the store's answer that nothing is held. A purchase still standing that cannot be confirmed is not: read as nothing bought, it put the paywall in front of someone who may have paid.
                reading = purchases.contains { !$0.isRevoked } ? .unconfirmed : .nothingBought
                receipt = nil
                return
            }
            let ofThePlan = live.filter { $0.plan == plan }
            // A lifetime receipt over a subscription's for the same plan: it is the one that never lapses under a running session.
            let stated = ofThePlan.first(where: \.isLifetime) ?? ofThePlan.first
            reading = .bought(plan, ownsLifetime: live.contains(where: \.isLifetime))
            receipt = stated?.receipt
        }
    }
}
