import Testing

@testable import PeeringKit

struct EntitlementTests {
    typealias Store = Entitlement.StoreReading
    typealias Install = Entitlement.InstallReading

    struct Row: Sendable, CustomTestStringConvertible {
        let store: Store
        let install: Install
        var planOverride: RelayPlan?
        let standing: Entitlement.Standing

        var testDescription: String { "\(store), \(install), override \(planOverride?.rawValue ?? "off")" }
    }

    /// Every pairing of what the App Store and the install record can say, with no override.
    static let table: [Row] = [
        Row(store: .loading, install: .loading, standing: .loading),
        Row(store: .loading, install: .predatesPaywall, standing: .loading),
        Row(store: .loading, install: .arrivedAfterPaywall, standing: .loading),
        Row(store: .loading, install: .lookupFailed, standing: .loading),
        Row(store: .unconfirmed, install: .loading, standing: .unconfirmed),
        Row(store: .unconfirmed, install: .predatesPaywall, standing: .unconfirmed),
        Row(store: .unconfirmed, install: .arrivedAfterPaywall, standing: .unconfirmed),
        Row(store: .unconfirmed, install: .lookupFailed, standing: .unconfirmed),
        Row(store: .nothingBought, install: .loading, standing: .loading),
        Row(store: .nothingBought, install: .predatesPaywall, standing: .free),
        Row(store: .nothingBought, install: .arrivedAfterPaywall, standing: .mustBuy),
        Row(store: .nothingBought, install: .lookupFailed, standing: .mustBuy),
        Row(store: .bought(.relay, ownsLifetime: false), install: .loading, standing: .paid(.relay)),
        Row(store: .bought(.pro, ownsLifetime: false), install: .arrivedAfterPaywall, standing: .paid(.pro)),
        Row(store: .bought(.pro, ownsLifetime: true), install: .lookupFailed, standing: .paid(.pro)),
        Row(store: .bought(.pro, ownsLifetime: false), install: .predatesPaywall, standing: .paid(.pro)),
    ]

    @Test(arguments: table)
    func theStoreAndTheInstallDecideTheStanding(row: Row) {
        #expect(Entitlement(store: row.store, install: row.install).standing == row.standing)
    }

    /// A developer override is taken before anything the store says, loading included.
    static let overridden: [Row] = [
        Row(store: .loading, install: .loading, planOverride: .pro, standing: .paid(.pro)),
        Row(store: .nothingBought, install: .arrivedAfterPaywall, planOverride: .relay, standing: .paid(.relay)),
        Row(store: .bought(.pro, ownsLifetime: true), install: .predatesPaywall, planOverride: .free, standing: .mustBuy),
        Row(store: .unconfirmed, install: .predatesPaywall, planOverride: .free, standing: .mustBuy),
    ]

    @Test(arguments: overridden)
    func aDeveloperOverrideDecidesTheStandingAlone(row: Row) {
        let entitlement = Entitlement(store: row.store, install: row.install, planOverride: row.planOverride)
        #expect(entitlement.standing == row.standing)
    }

    @Test func anOverrideNeverChangesWhatTheRelayIsTold() {
        let pretendingPro = Entitlement(store: .nothingBought, install: .arrivedAfterPaywall, planOverride: .pro)
        #expect(pretendingPro.provenPlan == nil)
        #expect(pretendingPro.planStatedToRelay == .free)

        let pretendingFree = Entitlement(store: .bought(.pro, ownsLifetime: true), install: .predatesPaywall, planOverride: .free)
        #expect(pretendingFree.provenPlan == .pro)
        #expect(pretendingFree.planStatedToRelay == .pro)
        #expect(pretendingFree.ownsLifetime)
    }

    @Test func theRelayIsToldFreeUntilTheStoreProvesAPurchase() {
        for store in [Store.loading, .unconfirmed, .nothingBought] {
            let entitlement = Entitlement(store: store, install: .predatesPaywall)
            #expect(entitlement.provenPlan == nil)
            #expect(entitlement.planStatedToRelay == .free)
            #expect(!entitlement.ownsLifetime)
        }
        #expect(Entitlement(store: .bought(.relay, ownsLifetime: false), install: .loading).planStatedToRelay == .relay)
    }

    @Test func aRestoredPurchaseLiftsTheGateItStoodBehind() {
        let before = Entitlement(store: .nothingBought, install: .arrivedAfterPaywall)
        let restored = Entitlement(store: .bought(.pro, ownsLifetime: true), install: .arrivedAfterPaywall)
        #expect(before.paywall(at: .connecting) == .unlock)
        #expect(restored.paywall(at: .connecting) == nil)
        #expect(restored.relayLimit == .unlimited)
    }

    @Test func aLapsedOrRefundedPurchaseOwesAgainUnlessTheInstallIsEarlier() {
        #expect(Entitlement(store: .nothingBought, install: .arrivedAfterPaywall).standing == .mustBuy)
        #expect(Entitlement(store: .nothingBought, install: .predatesPaywall).standing == .free)
    }

    @Test func thePlanNamedInCopyIsMissingWhileItIsNotKnown() {
        #expect(entitlement(.loading).plan == nil)
        #expect(entitlement(.unconfirmed).plan == nil)
        #expect(entitlement(.mustBuy).plan == .free)
        #expect(entitlement(.free).plan == .free)
        #expect(entitlement(.paid(.relay)).plan == .relay)
        #expect(entitlement(.paid(.pro)).plan == .pro)
    }
}

/// Facts that land on each standing, for the tests of what a standing answers.
func entitlement(_ standing: Entitlement.Standing) -> Entitlement {
    switch standing {
    case .loading: return Entitlement(store: .loading, install: .loading)
    case .unconfirmed: return Entitlement(store: .unconfirmed, install: .arrivedAfterPaywall)
    case .mustBuy: return Entitlement(store: .nothingBought, install: .arrivedAfterPaywall)
    case .free: return Entitlement(store: .nothingBought, install: .predatesPaywall)
    case .paid(let plan): return Entitlement(store: .bought(plan, ownsLifetime: false), install: .arrivedAfterPaywall)
    }
}
