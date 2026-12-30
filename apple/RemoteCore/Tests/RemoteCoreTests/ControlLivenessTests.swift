import Foundation
import Testing

@testable import RemoteCore

/// Ready at 0, and answered at `reply` when one is given.
private func readyLiveness(answeredAt reply: Double? = nil) -> ControlLiveness {
    var liveness = ControlLiveness()
    liveness.becameReady(at: .at(0))
    if let reply { liveness.answer(at: reply) }
    return liveness
}

/// In seconds from the fixed start. Each result is taken into a constant before it is compared: `#expect` cannot hold a mutating call.
private extension ControlLiveness {
    mutating func look(at seconds: Double, picture: Double? = nil, moving: Bool = false) -> [Action] {
        check(now: .at(seconds), lastPictureAt: picture.map { .at($0) }, moveUnderway: moving)
    }

    @discardableResult
    mutating func answer(_ sequence: UInt64? = nil, at seconds: Double) -> Answer {
        pongArrived(sequence: sequence, at: .at(seconds))
    }
}

@Suite("A look at the control channel's silence")
struct ControlLivenessCheckTests {
    @Test func anAnsweredSessionWithAPictureArrivingAsksForNothing() {
        var liveness = readyLiveness(answeredAt: 9.5)
        let actions = liveness.look(at: 10, picture: 9.75)
        #expect(actions == [])
    }

    @Test func withNoPictureAndNoPathPongLatelyThePathIsPutUpForWeighing() {
        var liveness = readyLiveness(answeredAt: 9.5)
        let actions = liveness.look(at: 10, picture: 8)
        #expect(actions == [.considerLeavingPath(quietFor: .seconds(0.5))])
    }

    @Test func aQuietChannelIsSaidToBeStalledOnceAndItsNextAnswerTakesThatBack() {
        var liveness = readyLiveness(answeredAt: 8)
        let quiet = liveness.look(at: 10)
        let stillQuiet = liveness.look(at: 10.5)
        liveness.answer(at: 10.75)
        let answered = liveness.look(at: 11)

        #expect(quiet == [.reportStall(true), .considerLeavingPath(quietFor: .seconds(2))])
        #expect(stillQuiet == [.considerLeavingPath(quietFor: .seconds(2.5))])
        #expect(answered == [.reportStall(false), .considerLeavingPath(quietFor: .seconds(0.25))])
    }

    @Test func picturesHideAShortRunOfUnansweredPingsButNotALongOne() {
        var liveness = readyLiveness(answeredAt: 8)
        let short = liveness.look(at: 10, picture: 9.75)
        let long = liveness.look(at: 11.5, picture: 11.25)

        #expect(short == [])
        #expect(long == [.reportStall(true)])
    }

    @Test func aSessionNotAnsweredEvenOnceIsGivenFourSecondsBeforeItIsCalledStalled() {
        var liveness = readyLiveness()
        let early = liveness.look(at: 3.5)
        let late = liveness.look(at: 4.5)

        #expect(early == [.considerLeavingPath(quietFor: .seconds(3.5))])
        #expect(late == [.reportStall(true), .considerLeavingPath(quietFor: .seconds(4.5))])
    }

    @Test func aChannelSilentPastSixSecondsWithNothingElseArrivingIsDeclaredDead() {
        var liveness = readyLiveness(answeredAt: 4)
        let atTheLimit = liveness.look(at: 10)
        let pastIt = liveness.look(at: 10.5)

        #expect(atTheLimit == [.reportStall(true), .considerLeavingPath(quietFor: .seconds(6))])
        #expect(pastIt == [.considerLeavingPath(quietFor: .seconds(6.5)), .declareDead(quietFor: .seconds(6.5), routeAnsweredAgo: nil)])
    }

    @Test func aPathPongFromBeforeTheSilenceKeepsNothingAndIsNamedInTheVerdict() {
        var liveness = readyLiveness(answeredAt: 4)
        liveness.pathAnswered(at: .at(5.5))
        let actions = liveness.look(at: 10.5)

        #expect(actions == [
            .reportStall(true), .considerLeavingPath(quietFor: .seconds(6.5)), .declareDead(quietFor: .seconds(6.5), routeAnsweredAgo: .seconds(5)),
        ])
    }

    @Test func aPathPongLatelyKeepsTheSessionAsAPictureWouldThoughTheScreenSaysStalled() {
        var liveness = readyLiveness(answeredAt: 3.5)
        liveness.pathAnswered(at: .at(9.5))
        let actions = liveness.look(at: 10)
        #expect(actions == [.reportStall(true)])
    }

    @Test func pastEightSecondsWithoutAPongPicturesNoLongerKeepTheSession() {
        var liveness = readyLiveness(answeredAt: 1.5)
        let actions = liveness.look(at: 10, picture: 9.75)
        #expect(actions == [.reportStall(true), .declareDead(quietFor: .seconds(8.5), routeAnsweredAgo: nil)])
    }

    @Test func aMoveBackToTheRelayIsWaitedForUpToTwentySeconds() {
        var moving = readyLiveness(answeredAt: 3)
        let waitedFor = moving.look(at: 10, moving: true)
        var stuck = readyLiveness(answeredAt: 3)
        let givenUp = stuck.look(at: 23.5, moving: true)

        #expect(waitedFor == [.reportStall(true), .considerLeavingPath(quietFor: .seconds(7))])
        #expect(givenUp == [
            .reportStall(true), .considerLeavingPath(quietFor: .seconds(20.5)), .declareDead(quietFor: .seconds(20.5), routeAnsweredAgo: nil),
        ])
    }

    @Test func aPathThatMovedIsANewSilenceToJudgeAndStillEndsTheSessionWhenItStaysQuiet() {
        var liveness = readyLiveness(answeredAt: 3)
        liveness.pathMoved(at: .at(8))
        let justMoved = liveness.look(at: 10)
        let waiting = liveness.look(at: 12.5)
        let quietTooLong = liveness.look(at: 14.5)

        #expect(liveness.silenceRestartedAt == .at(8))
        #expect(justMoved == [.reportStall(true), .considerLeavingPath(quietFor: .seconds(7))])
        #expect(waiting == [.considerLeavingPath(quietFor: .seconds(9.5))])
        #expect(quietTooLong == [.considerLeavingPath(quietFor: .seconds(11.5)), .declareDead(quietFor: .seconds(11.5), routeAnsweredAgo: nil)])
    }

    @Test func theFirstLookAfterAFreezeAsksTheMacAndCountsTheSilenceFromThatLook() {
        var liveness = readyLiveness(answeredAt: 9.5)
        let beforeTheFreeze = liveness.look(at: 10, picture: 9.75)
        let onWaking = liveness.look(at: 40, picture: 9.75)
        let next = liveness.look(at: 40.5, picture: 9.75)

        #expect(beforeTheFreeze == [])
        #expect(onWaking == [.considerLeavingPath(quietFor: .seconds(30.5)), .sendPing(sinceLastCheck: .seconds(30))])
        #expect(liveness.silenceRestartedAt == .at(40))
        #expect(next == [.considerLeavingPath(quietFor: .seconds(31))])
    }

    @Test func aMacThatLeavesThePingAfterAFreezeUnansweredIsDeclaredDeadSixSecondsOn() {
        var liveness = readyLiveness(answeredAt: 9.5)
        _ = liveness.look(at: 10)
        _ = liveness.look(at: 40)
        let stalled = liveness.look(at: 42.5)
        let waiting = liveness.look(at: 44.5)
        let dead = liveness.look(at: 46.5)

        #expect(stalled == [.reportStall(true), .considerLeavingPath(quietFor: .seconds(33))])
        #expect(waiting == [.considerLeavingPath(quietFor: .seconds(35))])
        #expect(dead == [.considerLeavingPath(quietFor: .seconds(37)), .declareDead(quietFor: .seconds(37), routeAnsweredAgo: nil)])
    }

    @Test func aValueNeverToldTheSessionWasReadyEndsNothingOnARestartAlone() {
        var liveness = ControlLiveness()
        liveness.pathMoved(at: .at(0))
        let actions = liveness.look(at: 7)
        #expect(actions == [.reportStall(true), .considerLeavingPath(quietFor: nil)])
    }
}

@Suite("The stall said as a move starts")
struct ControlLivenessMoveStallTests {
    @Test func aReportedMoveRaisesItOnceAndARouteRenewalNever() {
        var liveness = readyLiveness(answeredAt: 9.5)
        let renewal = liveness.raisesStallAsMoveStarts(isReportedMove: false)
        let move = liveness.raisesStallAsMoveStarts(isReportedMove: true)
        let secondMove = liveness.raisesStallAsMoveStarts(isReportedMove: true)

        #expect(!renewal)
        #expect(move)
        #expect(!secondMove)
    }

    @Test func theNextLookDoesNotSayItAgainWhileTheChannelIsStillQuiet() {
        var liveness = readyLiveness(answeredAt: 8)
        _ = liveness.raisesStallAsMoveStarts(isReportedMove: true)
        let actions = liveness.look(at: 10, moving: true)
        #expect(actions == [.considerLeavingPath(quietFor: .seconds(2))])
    }

    /// The move restarts the silence that ends a session, which is not an answer: the notice used to vanish for a second and a half and come back.
    @Test func aMoveUnderAStallThatStandsDoesNotTakeItBackBeforeTheMacAnswers() {
        var liveness = readyLiveness(answeredAt: 8)
        let stalled = liveness.look(at: 10)
        liveness.pathMoved(at: .at(10.1))
        let moving = liveness.look(at: 10.5, moving: true)
        liveness.answer(at: 11)
        let answered = liveness.look(at: 11.25)

        #expect(stalled == [.reportStall(true), .considerLeavingPath(quietFor: .seconds(2))])
        #expect(moving == [.considerLeavingPath(quietFor: .seconds(2.5))])
        #expect(answered == [.reportStall(false), .considerLeavingPath(quietFor: .seconds(0.25))])
    }

    @Test func theNextLookTakesItBackWhenTheChannelIsAnswering() {
        var liveness = readyLiveness(answeredAt: 9.5)
        _ = liveness.raisesStallAsMoveStarts(isReportedMove: true)
        let actions = liveness.look(at: 10, picture: 9.75)
        #expect(actions == [.reportStall(false)])
    }
}

@Suite("Pings and their answers")
struct ControlLivenessAnswerTests {
    @Test func aPongIsMeasuredAgainstThePingItAnswersAndTheFigureIsTheMedian() {
        var liveness = readyLiveness()
        let first = liveness.pingSent(at: .at(1))
        let second = liveness.pingSent(at: .at(2))
        let toFirst = liveness.answer(first.sequence, at: 2.25)
        let toSecond = liveness.answer(second.sequence, at: 2.5)

        #expect(second.sequence > first.sequence)
        #expect(toFirst == ControlLiveness.Answer(afterGap: nil, roundTripMilliseconds: 1_250))
        #expect(toSecond == ControlLiveness.Answer(afterGap: nil, roundTripMilliseconds: 875))
        #expect(liveness.roundTripMilliseconds == 875)
    }

    @Test func aPongThatEchoesNothingAnswersTheOldestPingInFlight() {
        var liveness = readyLiveness()
        _ = liveness.pingSent(at: .at(1))
        _ = liveness.pingSent(at: .at(2))
        let answer = liveness.answer(at: 2.5)
        #expect(answer.roundTripMilliseconds == 1_500)
    }

    @Test func aPongForNoPingInFlightReportsNoRoundTripAndStillCountsAsAnAnswer() {
        var liveness = readyLiveness()
        let answer = liveness.answer(7, at: 3)

        #expect(answer == ControlLiveness.Answer(afterGap: nil, roundTripMilliseconds: nil))
        #expect(liveness.lastReplyAt == .at(3))
        #expect(liveness.roundTripMilliseconds == nil)
    }

    @Test func aRoundTripOlderThanTenSecondsLeavesTheFigure() {
        var liveness = readyLiveness()
        let early = liveness.pingSent(at: .at(1))
        liveness.answer(early.sequence, at: 1.25)
        let late = liveness.pingSent(at: .at(20))
        let answer = liveness.answer(late.sequence, at: 20.5)
        #expect(answer.roundTripMilliseconds == 500)
    }

    @Test func onlyAGapOfMoreThanASecondAndAHalfBetweenRepliesIsWorthALine() {
        var liveness = readyLiveness()
        let gaps = [1, 2, 3.5, 5.5].map { liveness.answer(at: $0).afterGap }
        #expect(gaps == [nil, nil, nil, .seconds(2)])
    }

    @Test func aQuestionIsAnsweredOnlyByAPongThatCameSinceItWasAsked() {
        var liveness = readyLiveness()
        #expect(!liveness.hasAnswered(since: .at(0)))

        liveness.answer(at: 3)
        #expect(liveness.hasAnswered(since: .at(2.5)))
        #expect(liveness.hasAnswered(since: .at(3)))
        #expect(!liveness.hasAnswered(since: .at(3.5)))
    }
}
