import Foundation
import Testing

@testable import RemoteCore

/// The timings come from a phone export of 2026-12-08, where sessions still carrying the picture were ended at six seconds.
@Suite("What keeps a session whose pongs have gone quiet")
struct ControlSilenceEvidenceTests {
    private let silence = ControlSilence()

    private func verdict(lastReplyAt: TimeInterval = 94, lastPictureAt: TimeInterval? = nil, moveUnderway: Bool = false, now: TimeInterval = 100.5) -> ControlSilence.Verdict {
        silence.judge(
            isReady: true, readyAt: 0, lastReplyAt: lastReplyAt, restartedAt: nil,
            previousCheckAt: now - 0.5, lastPictureAt: lastPictureAt, moveUnderway: moveUnderway, now: now
        )
    }

    @Test func pongsQuietWithNothingElseArrivingStillEndTheSession() {
        #expect(verdict() == .expired)
    }

    @Test func aPictureArrivingKeepsTheSessionThoughNoPongHasCome() {
        #expect(verdict(lastPictureAt: 100) == .healthy)
    }

    @Test func aPictureFromBeforeTheSilenceKeepsNothing() {
        #expect(verdict(lastPictureAt: 96) == .expired)
    }

    @Test func aMoveBackToTheRelayIsWaitedFor() {
        #expect(verdict(moveUnderway: true) == .healthy)
    }

    @Test func picturesWithNoPongForEightSecondsIsAStuckControlChannel() {
        #expect(verdict(lastReplyAt: 93, lastPictureAt: 100.4, now: 100.5) == .healthy)
        #expect(verdict(lastReplyAt: 92, lastPictureAt: 100.4, now: 100.5) == .expired)
    }

    @Test func aMovingPictureHidesAShortPongDelayButNotALongOne() {
        #expect(!ControlSilence.showsStall(picturesArriving: true, quietFor: 2))
        #expect(ControlSilence.showsStall(picturesArriving: true, quietFor: 3.5))
        #expect(ControlSilence.showsStall(picturesArriving: false, quietFor: 2))
    }

    @Test func aMoveIsStillWaitedForPastThePictureLimit() {
        #expect(verdict(lastReplyAt: 85, moveUnderway: true) == .healthy)
    }

    @Test func pastTheCeilingNeitherPicturesNorAMoveKeepTheSession() {
        #expect(verdict(lastReplyAt: 79, lastPictureAt: 100, moveUnderway: true) == .expired)
    }
}

@Suite("When the phone is moving back to the relay")
struct QuicDirectPathMoveTests {
    private let relay = QuicAddress(host: "65.21.127.107", port: 30_190)!
    private let peer = QuicAddress(host: "79.191.230.106", port: 53_110)!
    private let start = ContinuousClock.Instant.now

    private func onDirect() -> QuicDirectPathPolicy {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, now: start)
        _ = policy.handle(.validated(local: relay, peer: peer), now: start)
        return policy
    }

    @Test func aSessionOnTheDirectPathIsNotMoving() {
        #expect(!onDirect().isMovingToRelay(now: start + .seconds(1)))
    }

    @Test func aDirectPathThatWentSilentIsMovingUntilTheAllowanceRunsOut() {
        var policy = onDirect()
        let fellBack = start + .seconds(10)
        _ = policy.checkPath(now: fellBack, silence: .seconds(2))
        #expect(policy.isMovingToRelay(now: fellBack + .seconds(3)))
        #expect(!policy.isMovingToRelay(now: fellBack + .seconds(7)))
    }

    @Test func aSessionCarriedOntoTheRelayIsMovingUntilThePathValidates() {
        var policy = QuicDirectPathPolicy(role: .dialer, relay: relay, startsOnRelay: false, now: start)
        #expect(policy.isMovingToRelay(now: start + .seconds(2)))
        _ = policy.handle(.validated(local: relay, peer: relay), now: start + .seconds(2))
        #expect(!policy.isMovingToRelay(now: start + .seconds(3)))
    }

    @Test func theMacNeverWaitsOnAMove() {
        let policy = QuicDirectPathPolicy(role: .listener, relay: relay, startsOnRelay: false, now: start)
        #expect(!policy.isMovingToRelay(now: start))
    }
}
