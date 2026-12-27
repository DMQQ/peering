import Testing

@testable import PeeringKit

struct EntitlementStoreHoldingTests {
    typealias Purchase = Entitlement.HeldPurchase

    private func purchase(
        _ plan: Entitlement.PaidPlan?,
        isLifetime: Bool = false,
        isVerified: Bool = true,
        isRevoked: Bool = false,
        receipt: String = "receipt"
    ) -> Purchase {
        Purchase(plan: plan, isLifetime: isLifetime, isVerified: isVerified, isRevoked: isRevoked, receipt: receipt)
    }

    @Test func anEmptyAnswerIsNothingBoughtAndNotStillLoading() {
        let holding = Entitlement.StoreHolding([])
        #expect(holding.reading == .nothingBought)
        #expect(holding.receipt == nil)
    }

    @Test func oneSubscriptionIsItsPlanWithItsReceipt() {
        let holding = Entitlement.StoreHolding([purchase(.relay, receipt: "relay monthly")])
        #expect(holding.reading == .bought(.relay, ownsLifetime: false))
        #expect(holding.receipt == "relay monthly")
    }

    /// Someone who moved up holds two, and the relay meters by the receipt it is sent.
    @Test(arguments: [true, false])
    func theDearerOfTwoPlansWinsInEitherOrder(proFirst: Bool) {
        let pro = purchase(.pro, receipt: "pro")
        let relay = purchase(.relay, receipt: "relay")
        let holding = Entitlement.StoreHolding(proFirst ? [pro, relay] : [relay, pro])
        #expect(holding.reading == .bought(.pro, ownsLifetime: false))
        #expect(holding.receipt == "pro")
    }

    /// The lifetime receipt is the one that never lapses under a running session.
    @Test(arguments: [true, false])
    func aLifetimeReceiptIsStatedOverASubscriptionToTheSamePlan(lifetimeFirst: Bool) {
        let lifetime = purchase(.pro, isLifetime: true, receipt: "lifetime")
        let monthly = purchase(.pro, receipt: "monthly")
        let holding = Entitlement.StoreHolding(lifetimeFirst ? [lifetime, monthly] : [monthly, lifetime])
        #expect(holding.reading == .bought(.pro, ownsLifetime: true))
        #expect(holding.receipt == "lifetime")
    }

    @Test func aRefundedOrRevokedPurchaseIsNothingBought() {
        let holding = Entitlement.StoreHolding([purchase(.pro, isLifetime: true, isRevoked: true)])
        #expect(holding.reading == .nothingBought)
        #expect(holding.receipt == nil)
    }

    @Test func aRevokedPlanDoesNotOutrankTheOneStillHeld() {
        let holding = Entitlement.StoreHolding([
            purchase(.pro, isRevoked: true, receipt: "pro"),
            purchase(.relay, receipt: "relay"),
        ])
        #expect(holding.reading == .bought(.relay, ownsLifetime: false))
        #expect(holding.receipt == "relay")
    }

    @Test func aRevokedLifetimeIsNotOwned() {
        let holding = Entitlement.StoreHolding([
            purchase(.pro, isLifetime: true, isRevoked: true),
            purchase(.pro, receipt: "monthly"),
        ])
        #expect(holding.reading == .bought(.pro, ownsLifetime: false))
        #expect(holding.receipt == "monthly")
    }

    /// Treated as nothing bought, it put the paywall in front of someone who may have paid.
    @Test func aPurchaseThatFailsVerificationLeavesTheQuestionOpen() {
        let holding = Entitlement.StoreHolding([purchase(.pro, isVerified: false)])
        #expect(holding.reading == .unconfirmed)
        #expect(holding.receipt == nil)
    }

    @Test func aProductThisBuildDoesNotKnowLeavesTheQuestionOpen() {
        let holding = Entitlement.StoreHolding([purchase(nil)])
        #expect(holding.reading == .unconfirmed)
        #expect(holding.receipt == nil)
    }

    @Test func aConfirmedPurchaseDecidesWhateverElseCannotBeConfirmed() {
        let holding = Entitlement.StoreHolding([
            purchase(.pro, isVerified: false, receipt: "unverified"),
            purchase(nil, receipt: "unknown"),
            purchase(.relay, receipt: "relay"),
        ])
        #expect(holding.reading == .bought(.relay, ownsLifetime: false))
        #expect(holding.receipt == "relay")
    }

    @Test func aRevokedPurchaseThatAlsoFailsVerificationIsStillNothingBought() {
        let holding = Entitlement.StoreHolding([purchase(.pro, isVerified: false, isRevoked: true)])
        #expect(holding.reading == .nothingBought)
    }

    @Test func onlyAVerifiedUnrevokedPurchaseOfAKnownPlanIsLive() {
        #expect(purchase(.pro).isLive)
        #expect(!purchase(.pro, isVerified: false).isLive)
        #expect(!purchase(.pro, isRevoked: true).isLive)
        #expect(!purchase(nil).isLive)
    }
}
