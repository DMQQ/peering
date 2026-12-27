import Foundation
import Testing

@testable import PeeringKit

struct SleepDisabledClaimTests {
    private let temporary = TemporaryDefaults()

    private func withClaim(_ body: (SleepDisabledClaim, UserDefaults) -> Void) {
        let defaults = temporary.make()
        body(SleepDisabledClaim(defaults: defaults), defaults)
    }

    @Test func nothingIsHeldBeforeAnyCommand() {
        withClaim { claim, _ in
            #expect(!claim.isHeld)
        }
    }

    @Test func turningTheSettingOnIsClaimedBeforeTheCommandRuns() {
        withClaim { claim, _ in
            let heldBefore = claim.begin(disabling: true)
            #expect(!heldBefore)
            #expect(claim.isHeld)
        }
    }

    @Test func theClaimIsReadByALaterInstanceUnderTheKeyShippedBuildsWrote() {
        withClaim { claim, defaults in
            _ = claim.begin(disabling: true)
            #expect(defaults.bool(forKey: "sleepDisabledByThisApp"))
            #expect(SleepDisabledClaim(defaults: defaults).isHeld)
        }
    }

    @Test func aTurnOnThatFailedPutsTheClaimBackAsItWas() {
        withClaim { claim, _ in
            let heldBefore = claim.begin(disabling: true)
            claim.finish(disabling: true, succeeded: false, heldBefore: heldBefore)
            #expect(!claim.isHeld)
        }
    }

    @Test func aTurnOnThatFailedKeepsAClaimHeldFromBefore() {
        withClaim { claim, _ in
            _ = claim.begin(disabling: true)
            claim.finish(disabling: true, succeeded: true, heldBefore: false)

            let heldBefore = claim.begin(disabling: true)
            #expect(heldBefore)
            claim.finish(disabling: true, succeeded: false, heldBefore: heldBefore)
            #expect(claim.isHeld)
        }
    }

    @Test func aTurnOnThatSucceededKeepsTheClaim() {
        withClaim { claim, _ in
            let heldBefore = claim.begin(disabling: true)
            claim.finish(disabling: true, succeeded: true, heldBefore: heldBefore)
            #expect(claim.isHeld)
        }
    }

    @Test func theClaimIsStillHeldWhileATurnOffIsRunning() {
        withClaim { claim, _ in
            _ = claim.begin(disabling: true)
            let heldBefore = claim.begin(disabling: false)
            #expect(heldBefore)
            #expect(claim.isHeld)
        }
    }

    @Test func aTurnOffThatFailedKeepsTheClaim() {
        withClaim { claim, _ in
            _ = claim.begin(disabling: true)
            let heldBefore = claim.begin(disabling: false)
            claim.finish(disabling: false, succeeded: false, heldBefore: heldBefore)
            #expect(claim.isHeld)
        }
    }

    @Test func theClaimIsClearedOnceATurnOffSucceeded() {
        withClaim { claim, _ in
            _ = claim.begin(disabling: true)
            let heldBefore = claim.begin(disabling: false)
            claim.finish(disabling: false, succeeded: true, heldBefore: heldBefore)
            #expect(!claim.isHeld)
        }
    }

    @Test func turningOffSomebodyElsesSettingNeverClaimsIt() {
        withClaim { claim, _ in
            let heldBefore = claim.begin(disabling: false)
            #expect(!heldBefore)
            #expect(!claim.isHeld)
            claim.finish(disabling: false, succeeded: false, heldBefore: heldBefore)
            #expect(!claim.isHeld)
        }
    }

    @Test func droppingForgetsTheClaim() {
        withClaim { claim, _ in
            _ = claim.begin(disabling: true)
            claim.drop()
            #expect(!claim.isHeld)
        }
    }

    @Test(arguments: [
        // disabling, succeeded, heldBefore, held after
        (true, true, false, true),
        (true, true, true, true),
        (true, false, false, false),
        (true, false, true, true),
        (false, true, true, false),
        (false, true, false, false),
        (false, false, true, true),
        (false, false, false, false),
    ])
    func theClaimFollowsTheSettingOnlyWhenTheCommandSucceeded(disabling: Bool, succeeded: Bool, heldBefore: Bool, heldAfter: Bool) {
        #expect(SleepDisabledClaim.isHeldAfter(disabling: disabling, succeeded: succeeded, heldBefore: heldBefore) == heldAfter)
    }

    @Test func turningTheSettingOnNeedsNobodyToAsk() {
        #expect(SleepDisabledClaim.allowsUnasked(disabling: true, isHeld: false))
        #expect(SleepDisabledClaim.allowsUnasked(disabling: true, isHeld: true))
    }

    @Test func thisAppsOwnSettingMayBeTurnedOffWithNobodyAsking() {
        #expect(SleepDisabledClaim.allowsUnasked(disabling: false, isHeld: true))
    }

    @Test func somebodyElsesSettingIsNeverTurnedOffWithNobodyAsking() {
        #expect(!SleepDisabledClaim.allowsUnasked(disabling: false, isHeld: false))
    }
}
