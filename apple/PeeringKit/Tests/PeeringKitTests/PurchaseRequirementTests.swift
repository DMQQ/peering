import PeeringKit
import Testing

struct PurchaseRequirementTests {
    @Test func someoneWithoutAPlanWhoArrivedAfterThePaywallMustBuy() {
        #expect(PurchaseRequirement.applies(hasPlan: false, isGrandfathered: false))
    }

    @Test(arguments: [(true, false), (false, true), (true, true)])
    func aPlanOrAnEarlierInstallIsEnough(hasPlan: Bool, isGrandfathered: Bool) {
        #expect(!PurchaseRequirement.applies(hasPlan: hasPlan, isGrandfathered: isGrandfathered))
    }

    @Test func aProductionInstallOfAnEarlierBuildIsGrandfathered() {
        #expect(PurchaseRequirement.predatesPaywall(originalBuild: "202611011", isProduction: true))
    }

    @Test func theFirstPaywalledBuildIsNot() {
        #expect(!PurchaseRequirement.predatesPaywall(originalBuild: String(PurchaseRequirement.firstPaywalledBuild), isProduction: true))
    }

    @Test func theSandboxVersionGrandfathersNobody() {
        #expect(!PurchaseRequirement.predatesPaywall(originalBuild: "1.0", isProduction: false))
    }

    @Test func anUnreadableVersionGrandfathersNobody() {
        #expect(!PurchaseRequirement.predatesPaywall(originalBuild: "", isProduction: true))
    }
}
