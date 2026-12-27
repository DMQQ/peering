import Testing

@testable import RemoteCore

@Suite("The wait for the Mac's answer follows the connection")
struct CarryOverMoveWatchTests {
    private typealias Evidence = CarryOverPolicy.PathEvidence

    @Test("the wait is the path's floor, or the next ping and two round trips when that is longer, and never over 4 s")
    func theWindowGrowsWithTheRoundTrip() {
        #expect(CarryOverPolicy.answerWindow(after: 1.2, roundTrip: nil) == 1.2)
        #expect(CarryOverPolicy.answerWindow(after: 1.2, roundTrip: 0.05) == 1.2)
        #expect(abs(CarryOverPolicy.answerWindow(after: 1.2, roundTrip: 0.4) - 1.8) < 0.001)
        #expect(CarryOverPolicy.answerWindow(after: 2, roundTrip: 0.4) == 2)
        #expect(CarryOverPolicy.answerWindow(after: 2, roundTrip: 2.5) == 4)
    }

    @Test("a path that delivers packets but no reply is given 4 s, one that delivers nothing only its window")
    func packetsArrivingExtendTheWait() {
        let delivering = Evidence(transportQuietFor: 0.2, roundTrip: 0.1)
        let dead = Evidence(transportQuietFor: 2.5, roundTrip: 0.1)
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: nil, lastReplyAt: 99, now: 102.5, after: 2, evidence: delivering))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: nil, lastReplyAt: 99, now: 102.5, after: 2, evidence: dead))
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: nil, lastReplyAt: 99, now: 103.9, after: 2, evidence: delivering))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100, restartedAt: nil, lastReplyAt: 99, now: 104, after: 2, evidence: delivering))
    }

    @Test("a reply since the first of several moves answers them all")
    func aReplyBetweenTwoMovesIsAnAnswer() {
        #expect(!CarryOverPolicy.moveWentUnanswered(movedAt: 100.5, restartedAt: nil, lastReplyAt: 100.2, now: 130, after: 2, beganAt: 100))
        #expect(CarryOverPolicy.moveWentUnanswered(movedAt: 100.5, restartedAt: nil, lastReplyAt: 99.9, now: 130, after: 2, beganAt: 100))
    }

    /// 2026-12-27, 18:11: onto the relay at 24.031, onto the forwarded address at 24.551, ended at 25.776 by the relay's 1.2 s counted from the second move.
    @Test func aSecondMoveIsJudgedAsTheDirectPathItLandedOn() {
        var watch = CarryOverPolicy.MoveWatch()
        watch.moved(ontoRelay: true, arms: true, began: 23.386, lastReplyAt: 21.0, now: 24.031)
        #expect(watch.isOnRelay)
        watch.moved(ontoRelay: false, arms: true, lastReplyAt: 21.0, now: 24.551)
        #expect(!watch.isOnRelay)
        #expect(watch.beganAt == 23.386)
        let slow = Evidence(transportQuietFor: 0.3, roundTrip: 0.42)
        #expect(!watch.wentUnanswered(restartedAt: 24.551, lastReplyAt: 21.0, evidence: slow, now: 25.776))
        #expect(!watch.wentUnanswered(restartedAt: 24.551, lastReplyAt: 21.0, evidence: Evidence(), now: 26.5))
        #expect(watch.wentUnanswered(restartedAt: 24.551, lastReplyAt: 21.0, evidence: Evidence(), now: 26.6))
        // A pong from before the second move, but after the carry began, is the Mac following.
        #expect(!watch.wentUnanswered(restartedAt: 24.551, lastReplyAt: 24.2, evidence: Evidence(), now: 40))
    }

    @Test("on the relay the wait is the relay's 1.2 s")
    func aCarryOntoTheRelayKeepsItsOwnFloor() {
        var watch = CarryOverPolicy.MoveWatch()
        watch.moved(ontoRelay: true, arms: true, began: 98, lastReplyAt: 97, now: 100)
        #expect(!watch.wentUnanswered(restartedAt: nil, lastReplyAt: 97, evidence: Evidence(), now: 101.1))
        #expect(watch.wentUnanswered(restartedAt: nil, lastReplyAt: 97, evidence: Evidence(), now: 101.25))
    }

    @Test("a move the Mac need not answer starts no wait, but restarts one already running")
    func onlyAMoveTheMacHasToFollowStartsTheWait() {
        var watch = CarryOverPolicy.MoveWatch()
        // A direct path falling back to the relay route the Mac already uses.
        watch.moved(ontoRelay: true, arms: false, lastReplyAt: 99, now: 100)
        #expect(!watch.wentUnanswered(restartedAt: nil, lastReplyAt: 99, evidence: Evidence(), now: 130))

        watch.moved(ontoRelay: false, arms: true, lastReplyAt: 99, now: 200)
        watch.moved(ontoRelay: true, arms: false, lastReplyAt: 99, now: 201.5)
        #expect(watch.isOnRelay)
        #expect(!watch.wentUnanswered(restartedAt: nil, lastReplyAt: 99, evidence: Evidence(), now: 202.6))
        #expect(watch.wentUnanswered(restartedAt: nil, lastReplyAt: 99, evidence: Evidence(), now: 202.75))
    }

    @Test("a move after the last one was answered begins a new run")
    func anAnsweredRunEnds() {
        var watch = CarryOverPolicy.MoveWatch()
        watch.moved(ontoRelay: true, arms: true, began: 98, lastReplyAt: 97, now: 100)
        #expect(!watch.isAwaitingReply(lastReplyAt: 100.4))
        watch.moved(ontoRelay: false, arms: true, lastReplyAt: 100.4, now: 110)
        #expect(watch.beganAt == 110)
        #expect(watch.isAwaitingReply(lastReplyAt: 100.4))
        #expect(watch.wentUnanswered(restartedAt: nil, lastReplyAt: 100.4, evidence: Evidence(), now: 112))
    }
}
