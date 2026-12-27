import Testing

@testable import RemoteCore

@Suite("The one life of a client session")
struct ClientLifecycleTests {
    typealias State = ClientLifecycle.State
    typealias Step = ClientLifecycle.Step

    private static let busy = ClientSession.Phase.failed(ClientSession.Failure.busy.errorDescription ?? "")

    /// A lifecycle walked to where `steps` lead, each of which must be allowed.
    private static func lifecycle(after steps: [Step], sourceLocation: SourceLocation = #_sourceLocation) -> ClientLifecycle {
        var lifecycle = ClientLifecycle()
        for step in steps {
            #expect(lifecycle.take(step).wasTaken, "\(step) was refused from \(lifecycle.state)", sourceLocation: sourceLocation)
        }
        return lifecycle
    }

    private static let toHello: [Step] = [.dial(.opening), .connected]
    private static let toCommit: [Step] = toHello + [.pairingOpened]
    private static let toReveal: [Step] = toCommit + [.macCommitted]
    private static let toConfirmation: [Step] = toReveal + [.macRevealed(code: "123456")]
    private static let toPairResult: [Step] = toConfirmation + [.personAccepted]
    private static let toReady: [Step] = toHello + [.macIsPaired]

    /// Every state a session can be in before it ends, with the steps that reach it.
    private static let everyStateBeforeTheEnd: [[Step]] = [
        [], [.dial(.askingRelay)], [.dial(.opening)], toHello, toCommit, toReveal, toConfirmation, toPairResult, toReady, toReady + [.pictureArrived],
    ]

    /// Every step there is, for asking what a state refuses.
    private static let everyStep: [Step] = [
        .dial(.askingRelay), .dial(.opening), .relayAnswered, .connected, .macIsPaired, .pairingOpened, .macCommitted,
        .macRevealed(code: "123456"), .personAccepted, .macAccepted, .pictureArrived, .fail("gone"), .disconnect,
    ]

    // MARK: - The steps a session takes

    @Test func aNewSessionIsIdleAndHasReportedNothing() {
        let lifecycle = ClientLifecycle()
        #expect(lifecycle.state == .idle)
        #expect(lifecycle.phase == .idle)
        #expect(lifecycle.stage == .resolving)
    }

    @Test func aRelayedDialStartsByAskingTheRelayAndIsReportedAsConnecting() {
        var lifecycle = ClientLifecycle()
        let outcome = lifecycle.take(.dial(.askingRelay))
        #expect(outcome == .init(wasTaken: true, announces: .connecting))
        #expect(lifecycle.state == .dialling(.askingRelay))
        #expect(lifecycle.stage == .resolving)
    }

    @Test func aDirectDialStartsByOpeningTheConnection() {
        var lifecycle = ClientLifecycle()
        let outcome = lifecycle.take(.dial(.opening))
        #expect(outcome == .init(wasTaken: true, announces: .connecting))
        #expect(lifecycle.state == .dialling(.opening))
        #expect(lifecycle.stage == .connecting)
    }

    @Test func theRelaysAnswerMovesTheDialOnWithoutANewPhase() {
        var lifecycle = Self.lifecycle(after: [.dial(.askingRelay)])
        let outcome = lifecycle.take(.relayAnswered)
        #expect(outcome == .init(wasTaken: true, announces: nil))
        #expect(lifecycle.state == .dialling(.opening))
        #expect(lifecycle.stage == .connecting)
    }

    @Test func aConnectionThatIsUpAwaitsTheMacsHelloAndIsReportedAsHandshaking() {
        var lifecycle = Self.lifecycle(after: [.dial(.opening)])
        let outcome = lifecycle.take(.connected)
        #expect(outcome == .init(wasTaken: true, announces: .handshaking))
        #expect(lifecycle.state == .awaitingServerHello)
        #expect(lifecycle.stage == .handshake)
    }

    @Test func aPairedMacsHelloMakesTheSessionReady() {
        var lifecycle = Self.lifecycle(after: Self.toHello)
        let outcome = lifecycle.take(.macIsPaired)
        #expect(outcome == .init(wasTaken: true, announces: .ready))
        #expect(lifecycle.state == .ready(streaming: false))
        #expect(lifecycle.stage == .ready)
        #expect(lifecycle.isReady)
    }

    @Test func anUnpairedMacsHelloOpensThePairingWithoutANewPhase() {
        var lifecycle = Self.lifecycle(after: Self.toHello)
        let outcome = lifecycle.take(.pairingOpened)
        #expect(outcome == .init(wasTaken: true, announces: nil))
        #expect(lifecycle.state == .awaitingServerCommit)
        #expect(lifecycle.phase == .handshaking)
        #expect(lifecycle.stage == .pairing)
    }

    @Test func theMacsCommitmentIsFollowedByWaitingForItsReveal() {
        var lifecycle = Self.lifecycle(after: Self.toCommit)
        let outcome = lifecycle.take(.macCommitted)
        #expect(outcome == .init(wasTaken: true, announces: nil))
        #expect(lifecycle.state == .awaitingServerReveal)
        #expect(lifecycle.stage == .pairing)
    }

    @Test func theMacsRevealPutsTheDigitsInFrontOfThePerson() {
        var lifecycle = Self.lifecycle(after: Self.toReveal)
        let outcome = lifecycle.take(.macRevealed(code: "123456"))
        #expect(outcome == .init(wasTaken: true, announces: .confirming(code: "123456")))
        #expect(lifecycle.state == .awaitingUserConfirmation(code: "123456"))
        #expect(lifecycle.stage == .pairing)
    }

    @Test func acceptingTheDigitsWaitsForTheMacWithTheDigitsStillShown() {
        var lifecycle = Self.lifecycle(after: Self.toConfirmation)
        let outcome = lifecycle.take(.personAccepted)
        #expect(outcome == .init(wasTaken: true, announces: nil))
        #expect(lifecycle.state == .awaitingPairResult(code: "123456"))
        #expect(lifecycle.phase == .confirming(code: "123456"))
        #expect(lifecycle.stage == .pairing)
    }

    @Test func theMacAcceptingThePairingMakesTheSessionReady() {
        var lifecycle = Self.lifecycle(after: Self.toPairResult)
        let outcome = lifecycle.take(.macAccepted)
        #expect(outcome == .init(wasTaken: true, announces: .ready))
        #expect(lifecycle.state == .ready(streaming: false))
        #expect(lifecycle.stage == .ready)
    }

    @Test func theFirstPictureMovesAReadySessionToStreamingOnce() {
        var lifecycle = Self.lifecycle(after: Self.toReady)
        #expect(lifecycle.take(.pictureArrived) == .init(wasTaken: true, announces: nil))
        #expect(lifecycle.state == .ready(streaming: true))
        #expect(lifecycle.stage == .streaming)
        #expect(lifecycle.isReady)
        #expect(lifecycle.take(.pictureArrived) == .init(wasTaken: false, announces: nil))
    }

    // MARK: - How it ends

    @Test(arguments: everyStateBeforeTheEnd.dropFirst())
    func aSessionThatHoldsAConnectionFailsFromWhereverItIs(_ steps: [Step]) {
        var lifecycle = Self.lifecycle(after: steps)
        let reached = lifecycle.stage
        let outcome = lifecycle.take(.fail("gone"))
        #expect(outcome == .init(wasTaken: true, announces: .failed("gone")))
        #expect(lifecycle.state == .ended(.failed("gone"), reached: reached))
        #expect(lifecycle.stage == reached, "the stage a failure reports is the one the session had reached")
    }

    @Test func aSessionThatNeverDialledCannotFail() {
        var lifecycle = ClientLifecycle()
        #expect(lifecycle.take(.fail("gone")) == .init(wasTaken: false, announces: nil))
        #expect(lifecycle.state == .idle)
    }

    @Test(arguments: everyStateBeforeTheEnd)
    func aDisconnectEndsASessionFromWhereverItIs(_ steps: [Step]) {
        var lifecycle = Self.lifecycle(after: steps)
        let reached = lifecycle.stage
        let outcome = lifecycle.take(.disconnect)
        #expect(outcome == .init(wasTaken: true, announces: .disconnected))
        #expect(lifecycle.state == .ended(.disconnected, reached: reached))
    }

    @Test func aFailedSessionThatIsDisconnectedReadsAsDisconnectedAtTheStageItFailedAt() {
        var lifecycle = Self.lifecycle(after: Self.toReady + [.fail("gone")])
        let outcome = lifecycle.take(.disconnect)
        #expect(outcome == .init(wasTaken: true, announces: .disconnected))
        #expect(lifecycle.state == .ended(.disconnected, reached: .ready))
    }

    @Test func aSecondFailureIsRefusedAndTheFirstStands() {
        var lifecycle = Self.lifecycle(after: Self.toReady + [.fail("gone")])
        #expect(lifecycle.take(.fail("again")) == .init(wasTaken: false, announces: nil))
        #expect(lifecycle.phase == .failed("gone"))
    }

    @Test func aSecondDisconnectIsRefusedAndReportsNothing() {
        var lifecycle = Self.lifecycle(after: Self.toReady + [.disconnect])
        #expect(lifecycle.take(.disconnect) == .init(wasTaken: false, announces: nil))
        #expect(lifecycle.phase == .disconnected)
    }

    @Test func aFailureAfterADisconnectIsRefused() {
        var lifecycle = Self.lifecycle(after: Self.toReady + [.disconnect])
        #expect(lifecycle.take(.fail("gone")) == .init(wasTaken: false, announces: nil))
        #expect(lifecycle.phase == .disconnected)
    }

    @Test(arguments: everyStep.filter { $0 != .disconnect })
    func nothingButADisconnectMovesAFailedSession(_ step: Step) {
        var lifecycle = Self.lifecycle(after: Self.toHello + [.fail("gone")])
        let before = lifecycle
        #expect(!lifecycle.take(step).wasTaken)
        #expect(lifecycle == before)
    }

    @Test(arguments: everyStep)
    func nothingMovesADisconnectedSession(_ step: Step) {
        var lifecycle = Self.lifecycle(after: Self.toHello + [.disconnect])
        let before = lifecycle
        #expect(!lifecycle.take(step).wasTaken)
        #expect(lifecycle == before)
    }

    // MARK: - What is refused

    @Test(arguments: everyStateBeforeTheEnd.dropFirst() + [toReady + [.fail("gone")], toReady + [.disconnect], [.disconnect]])
    func aSessionDialsOnceAndASecondDialIsToldItIsBusy(_ steps: [Step]) {
        var lifecycle = Self.lifecycle(after: steps)
        let before = lifecycle
        #expect(lifecycle.take(.dial(.opening)) == .init(wasTaken: false, announces: Self.busy))
        #expect(lifecycle == before, "a refused dial moved the session")
    }

    @Test(arguments: [Step.macIsPaired, .macAccepted, .pictureArrived, .connected, .relayAnswered])
    func anIdleSessionCannotSkipTheDial(_ step: Step) {
        var lifecycle = ClientLifecycle()
        #expect(lifecycle.take(step) == .init(wasTaken: false, announces: nil))
        #expect(lifecycle.state == .idle)
    }

    @Test func aDialStillAskingTheRelayIsNotYetConnected() {
        var lifecycle = Self.lifecycle(after: [.dial(.askingRelay)])
        #expect(!lifecycle.take(.connected).wasTaken)
        #expect(lifecycle.state == .dialling(.askingRelay))
    }

    @Test func aPairingStepOutOfOrderIsRefused() {
        var awaitingCommit = Self.lifecycle(after: Self.toCommit)
        #expect(!awaitingCommit.take(.macRevealed(code: "123456")).wasTaken, "a reveal was taken before the commitment")
        #expect(!awaitingCommit.take(.personAccepted).wasTaken)
        #expect(!awaitingCommit.take(.macAccepted).wasTaken)
        #expect(awaitingCommit.state == .awaitingServerCommit)

        var awaitingReveal = Self.lifecycle(after: Self.toReveal)
        #expect(!awaitingReveal.take(.macCommitted).wasTaken, "a second commitment was taken")
        #expect(!awaitingReveal.take(.macAccepted).wasTaken)
        #expect(awaitingReveal.state == .awaitingServerReveal)

        var confirming = Self.lifecycle(after: Self.toConfirmation)
        #expect(!confirming.take(.macAccepted).wasTaken, "the Mac's result was taken before the person answered")
        #expect(!confirming.take(.macIsPaired).wasTaken)
        #expect(confirming.state == .awaitingUserConfirmation(code: "123456"))
    }

    @Test func aMacThatSaysItIsPairedCannotCutAPairingShort() {
        var lifecycle = Self.lifecycle(after: Self.toCommit)
        #expect(!lifecycle.take(.macIsPaired).wasTaken)
        #expect(!lifecycle.isReady)
    }

    @Test func aReadySessionTakesNoHandshakeStep() {
        var lifecycle = Self.lifecycle(after: Self.toReady)
        for step in [Step.connected, .macIsPaired, .pairingOpened, .macCommitted, .macRevealed(code: "123456"), .personAccepted, .macAccepted] {
            #expect(!lifecycle.take(step).wasTaken, "\(step) was taken by a ready session")
        }
        #expect(lifecycle.state == .ready(streaming: false))
    }

    // MARK: - What is read off the state

    @Test func onlyTheStatesWaitingOnTheMacCountTowardTheHandshakeDeadline() {
        #expect(Self.lifecycle(after: Self.toHello).awaitsTheMac)
        #expect(Self.lifecycle(after: Self.toCommit).awaitsTheMac)
        #expect(Self.lifecycle(after: Self.toReveal).awaitsTheMac)
        #expect(!ClientLifecycle().awaitsTheMac)
        #expect(!Self.lifecycle(after: [.dial(.opening)]).awaitsTheMac)
        #expect(!Self.lifecycle(after: Self.toConfirmation).awaitsTheMac, "the person comparing digits is not the Mac stalling")
        #expect(!Self.lifecycle(after: Self.toPairResult).awaitsTheMac)
        #expect(!Self.lifecycle(after: Self.toReady).awaitsTheMac)
        #expect(!Self.lifecycle(after: Self.toHello + [.fail("gone")]).awaitsTheMac)
    }

    @Test func aSessionIsLiveFromItsDialUntilItEnds() {
        #expect(!ClientLifecycle().isLive)
        for steps in Self.everyStateBeforeTheEnd.dropFirst() {
            #expect(Self.lifecycle(after: steps).isLive, "not live after \(steps)")
        }
        #expect(!Self.lifecycle(after: Self.toReady + [.fail("gone")]).isLive)
        #expect(!Self.lifecycle(after: Self.toReady + [.disconnect]).isLive)
    }

    @Test func theMacHasBeenReachedFromTheHelloUntilTheEnd() {
        #expect(!ClientLifecycle().hasReachedTheMac)
        #expect(!Self.lifecycle(after: [.dial(.opening)]).hasReachedTheMac)
        #expect(Self.lifecycle(after: Self.toHello).hasReachedTheMac)
        #expect(Self.lifecycle(after: Self.toConfirmation).hasReachedTheMac)
        #expect(Self.lifecycle(after: Self.toReady).hasReachedTheMac)
        #expect(!Self.lifecycle(after: Self.toReady + [.disconnect]).hasReachedTheMac)
    }

    @Test(arguments: everyStateBeforeTheEnd)
    func thePhaseHoldsASessionExactlyWhileItIsLive(_ steps: [Step]) {
        let lifecycle = Self.lifecycle(after: steps)
        #expect(lifecycle.phase.holdsSession == lifecycle.isLive)
    }
}
