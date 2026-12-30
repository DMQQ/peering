import Testing

@testable import PeeringKit

struct RelayPlanTests {
    @Test func onlyTheFreePlanIsMeteredAtThirtyMinutes() {
        let thirtyMinutes: Double = 1_800
        #expect(RelayPlan.free.allowanceSeconds == thirtyMinutes)
        #expect(RelayPlan.relay.allowanceSeconds == nil)
        #expect(RelayPlan.pro.allowanceSeconds == nil)
    }

    /// Pinned because the paywall copy quotes it beside the relay's own limit.
    @Test func theAllowanceIsSpelledAsTheProductPromisesIt() {
        #expect(RelayPlan.free.allowanceSpelling == "30 minutes")
        #expect(RelayPlan.relay.allowanceSpelling == "unlimited relay")
        #expect(RelayPlan.pro.allowanceSpelling == "unlimited relay")
    }

    @Test func thePlansAreToldApartByName() {
        #expect(Set(RelayPlan.allCases.map(\.name)).count == RelayPlan.allCases.count)
    }
}
