import Testing

@testable import PeeringKit

struct EntitlementPaywallTests {
    typealias Door = Entitlement.PaywallDoor

    static let notKnown: [Entitlement.Standing] = [.loading, .unconfirmed]
    static let paid: [Entitlement.Standing] = [.paid(.relay), .paid(.pro)]

    @Test(arguments: paid, Door.allCases)
    func someoneWhoPaidIsNeverShownAPaywall(standing: Entitlement.Standing, door: Door) {
        #expect(entitlement(standing).paywall(at: door) == nil)
    }

    @Test(arguments: Door.allCases)
    func nobodyIsShownAPaywallWhileTheStoreHasNotAnswered(door: Door) {
        #expect(entitlement(.loading).paywall(at: door) == nil)
    }

    @Test(arguments: [Door.connecting, .tourEnd, .afterSession, .relayRefusal])
    func aPurchaseThatCannotBeConfirmedIsNeverSoldAtUnasked(door: Door) {
        #expect(entitlement(.unconfirmed).paywall(at: door) == nil)
    }

    /// Restore purchases is on the paywall, so the door a person opens themself stays, and it opens on restoring.
    @Test func aPurchaseThatCannotBeConfirmedCanStillOpenThePlansFromSettings() {
        #expect(entitlement(.unconfirmed).paywall(at: .settings) == .restore)
    }

    /// The relay would meter them at the free allowance, but the app connects to nothing, so no door opens on free relay time.
    @Test(arguments: Door.allCases)
    func someoneWhoMustBuyIsAskedToUnlockAtEveryDoor(door: Door) {
        #expect(entitlement(.mustBuy).paywall(at: door) == .trial)
    }

    @Test(arguments: [Door.connecting, .tourEnd])
    func anEarlierInstallConnectsWithoutBuying(door: Door) {
        #expect(entitlement(.free).paywall(at: door) == nil)
    }

    @Test(arguments: [Door.settings, .afterSession, .relayRefusal])
    func anEarlierInstallIsOfferedTheUpgrade(door: Door) {
        #expect(entitlement(.free).paywall(at: door) == .upgrade)
    }

    @Test func aSlowInstallLookupStopsNobodyWhoMayHaveHadTheAppBefore() {
        let waiting = Entitlement(store: .nothingBought, install: .loading)
        for door in Door.allCases {
            #expect(waiting.paywall(at: door) == nil)
        }
    }

    /// Offline at launch would otherwise be a way past the paywall.
    @Test func aFailedInstallLookupGrandfathersNobody() {
        let failed = Entitlement(store: .nothingBought, install: .lookupFailed)
        #expect(failed.paywall(at: .connecting) == .trial)
    }

    @Test func aFailedInstallLookupNeverStopsSomeoneWhoPaid() {
        let paidOffline = Entitlement(store: .bought(.pro, ownsLifetime: false), install: .lookupFailed)
        for door in Door.allCases {
            #expect(paidOffline.paywall(at: door) == nil)
        }
    }

    @Test func onlyAKnownUnpaidStandingCapsTheRelayedPicture() {
        #expect(entitlement(.mustBuy).capsRelayedPicture)
        #expect(entitlement(.free).capsRelayedPicture)
        for standing in Self.notKnown + Self.paid {
            #expect(!entitlement(standing).capsRelayedPicture)
        }
    }
}
