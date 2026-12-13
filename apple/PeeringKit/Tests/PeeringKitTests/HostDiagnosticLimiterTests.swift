import Foundation
import Testing
@testable import PeeringKit

struct HostDiagnosticLimiterTests {
    private typealias Name = HostVideoEvent.Name

    @Test func aBurstGetsThroughUpToTheBudgetAndTheRestIsHeld() {
        var limiter = HostDiagnosticLimiter<Name>(perWindow: 2)
        let start = ContinuousClock.now
        let first = limiter.admit(.captureFailed, at: start)
        let second = limiter.admit(.captureFailed, at: start + .seconds(1))
        let third = limiter.admit(.captureFailed, at: start + .seconds(2))
        #expect(first == 0)
        #expect(second == 0)
        #expect(third == nil)
    }

    @Test func theFirstEventOfTheNextWindowSaysHowManyWereHeld() {
        var limiter = HostDiagnosticLimiter<Name>(perWindow: 1)
        let start = ContinuousClock.now
        let sent = limiter.admit(.keyframe, at: start)
        let heldOnce = limiter.admit(.keyframe, at: start + .seconds(10))
        let heldTwice = limiter.admit(.keyframe, at: start + .seconds(20))
        let nextWindow = limiter.admit(.keyframe, at: start + HostDiagnosticLimiter<Name>.window + .seconds(1))
        #expect(sent == 0)
        #expect(heldOnce == nil)
        #expect(heldTwice == nil)
        #expect(nextWindow == 2)
    }

    @Test func eachEventHasABudgetOfItsOwn() {
        var limiter = HostDiagnosticLimiter<Name>(perWindow: 1)
        let now = ContinuousClock.now
        let failure = limiter.admit(.captureFailed, at: now)
        let client = limiter.admit(.videoClient, at: now)
        let secondFailure = limiter.admit(.captureFailed, at: now)
        #expect(failure == 0)
        #expect(client == 0)
        #expect(secondFailure == nil)
    }

    @Test func aBudgetOfZeroStillLetsTheFirstEventThrough() {
        var limiter = HostDiagnosticLimiter<Name>(perWindow: 0)
        let now = ContinuousClock.now
        let first = limiter.admit(.captureWedged, at: now)
        let second = limiter.admit(.captureWedged, at: now)
        #expect(first == 0)
        #expect(second == nil)
    }

    @Test func theBudgetRefillsExactlyAtTheEndOfTheWindowAndNotBefore() {
        var limiter = HostDiagnosticLimiter<Name>(perWindow: 1)
        let start = ContinuousClock.now
        _ = limiter.admit(.health, at: start)
        let justBefore = limiter.admit(.health, at: start + HostDiagnosticLimiter<Name>.window - .milliseconds(1))
        let atTheEnd = limiter.admit(.health, at: start + HostDiagnosticLimiter<Name>.window)
        #expect(justBefore == nil)
        #expect(atTheEnd == 1)
    }
}
