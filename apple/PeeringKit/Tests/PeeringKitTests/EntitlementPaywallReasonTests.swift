import Foundation
import Testing

@testable import PeeringKit

struct EntitlementPaywallReasonTests {
    typealias Reason = Entitlement.PaywallReason

    static let everyReason: [Reason] = [.trial, .upgrade, .restore, .firstSession, .runningLow(remaining: 240), .quotaExhausted]
    static let aboutRelayTime: [Reason] = [.upgrade, .firstSession, .runningLow(remaining: 240), .quotaExhausted]

    @Test(arguments: everyReason)
    func someoneWhoMustBuyIsNeverToldAboutAFreeTier(asked: Reason) {
        #expect(entitlement(.mustBuy).paywallReason(asked: asked) == .trial)
    }

    @Test(arguments: aboutRelayTime)
    func anEarlierInstallHearsTheMomentThePaywallOpenedFor(asked: Reason) {
        #expect(entitlement(.free).paywallReason(asked: asked) == asked)
    }

    /// Everything already works for them, so "connects to nothing until you buy" would be false.
    @Test func anEarlierInstallIsNeverToldItMustBuy() {
        #expect(entitlement(.free).paywallReason(asked: .trial) == .upgrade)
    }

    @Test(arguments: everyReason)
    func aPurchaseThatCannotBeConfirmedIsOfferedARestoreBeforeAnythingElse(asked: Reason) {
        #expect(entitlement(.unconfirmed).paywallReason(asked: asked) == .restore)
    }

    /// The tour builds its last page before the store answers.
    @Test func theTourKeepsItsWordsWhileTheStoreHasNotAnswered() {
        #expect(entitlement(.loading).paywallReason(asked: .trial) == .trial)
    }

    @Test func theOfferPolicysReasonsKeepTheirMeaning() {
        #expect(Reason(.firstSession) == .firstSession)
        #expect(Reason(.runningLow(remaining: 90)) == .runningLow(remaining: 90))
        #expect(Reason(.quotaExhausted) == .quotaExhausted)
    }
}
