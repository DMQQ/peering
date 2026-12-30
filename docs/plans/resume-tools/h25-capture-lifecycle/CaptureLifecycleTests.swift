import RemoteCore
import Testing

@testable import PeeringKit

struct CaptureLifecycleTests {
    private typealias Effect = CaptureLifecycle.Effect
    private static let display = CaptureSource.display(1)
    private static let window = CaptureSource.window(7)
    private static let app = CaptureSource.application(55)

    /// A Mac whose own choice is the display, driven an event at a time.
    private struct Mac {
        var life = CaptureLifecycle()
        var now = 0.0

        @discardableResult
        mutating func on(_ event: CaptureLifecycle.Event) -> [Effect] {
            life.handle(event, at: now, default: display)
        }

        /// Watched, with a picture coming out of `source`.
        static func capturing(_ source: CaptureSource) -> Mac {
            var mac = Mac()
            mac.on(.sourceNamed(source))
            mac.on(.viewerAttached(mustRestart: false))
            mac.on(.started)
            mac.on(.frameDelivered)
            return mac
        }
    }

    // MARK: - Attaching

    @Test func aNewViewerIsGivenTimeToNameItsSourceBeforeTheMacPicks() {
        var mac = Mac()
        #expect(mac.on(.viewerAttached(mustRestart: false)) == [.awaitChoice(token: 1)])
        #expect(mac.life.state == .idle)
        #expect(mac.on(.choiceTimeOver(token: 1)) == [.start(Self.display, trigger: .attach)])
    }

    @Test func aSourceNamedInThatTimeIsStartedAtOnceAndAlone() {
        var mac = Mac()
        mac.on(.viewerAttached(mustRestart: false))
        #expect(mac.on(.sourceNamed(Self.window)) == [.start(Self.window, trigger: .attach)])
        #expect(mac.on(.choiceTimeOver(token: 1)).isEmpty)
    }

    @Test func aViewerOfWhatIsRunningGetsAKeyframeAndNoRestart() {
        var mac = Mac.capturing(Self.window)
        #expect(mac.on(.viewerAttached(mustRestart: false)) == [.requestKeyframe])
        #expect(mac.life.state == .capturing(Self.window))
    }

    @Test func aViewerThatCannotUseWhatIsRunningHasItStartedAgain() {
        var mac = Mac.capturing(Self.window)
        #expect(mac.on(.viewerAttached(mustRestart: true)) == [.start(Self.window, trigger: .attach)])
    }

    // MARK: - The first frame

    @Test func aStartIsWatchedUntilItsFirstFrame() {
        var mac = Mac()
        mac.on(.sourceNamed(Self.window))
        mac.on(.viewerAttached(mustRestart: false))
        #expect(mac.on(.started) == [.sourceChanged(Self.window), .watchForFirstFrame(Self.window), .requestKeyframe])
        #expect(mac.on(.frameDelivered) == [.endFirstFrameWatch])
        #expect(mac.on(.frameDelivered).isEmpty)
    }

    /// The watch was armed after that frame, and over a still screen it then reported a stream that had delivered.
    @Test func aFrameThatBeatTheReportOfItsStartLeavesNothingToWatchFor() {
        var mac = Mac()
        mac.on(.sourceNamed(Self.window))
        mac.on(.viewerAttached(mustRestart: false))
        mac.on(.frameDelivered)
        #expect(mac.on(.started) == [.sourceChanged(Self.window), .requestKeyframe])
        #expect(mac.life.state == .capturing(Self.window))
    }

    // MARK: - One thing under way at a time

    @Test func whatIsAskedDuringAStartWaitsForItAndTheNewestAskWins() {
        var mac = Mac.capturing(Self.display)
        #expect(mac.on(.switchAsked(Self.window)) == [.start(Self.window, trigger: .sourceSwitch)])
        #expect(mac.on(.switchAsked(Self.display)).isEmpty)
        #expect(mac.on(.switchAsked(Self.app)).isEmpty)
        #expect(mac.on(.started).last == .start(Self.app, trigger: .sourceSwitch))
    }

    @Test func aViewerArrivingWhileTheCaptureStopsHasItStartedOnceTheStopIsDone() {
        var mac = Mac.capturing(Self.display)
        #expect(mac.on(.viewersLeft(keepsCapturing: false)) == [.endFirstFrameWatch, .stop])
        mac.on(.sourceNamed(Self.window))
        #expect(mac.on(.viewerAttached(mustRestart: false)).isEmpty)
        #expect(mac.on(.stopped) == [.sourceChanged(nil), .start(Self.window, trigger: .attach)])
    }

    @Test func viewersLeavingDuringAStartHaveItStoppedAfterwards() {
        var mac = Mac.capturing(Self.display)
        mac.on(.switchAsked(Self.window))
        #expect(mac.on(.viewersLeft(keepsCapturing: false)).isEmpty)
        #expect(mac.on(.started).suffix(2) == [.endFirstFrameWatch, .stop])
        mac.on(.stopped)
        #expect(mac.life.state == .idle)
    }

    @Test func aSwitchNobodyWatchesIsOnlyRemembered() {
        var mac = Mac()
        #expect(mac.on(.switchAsked(Self.window)).isEmpty)
        #expect(mac.on(.viewerAttached(mustRestart: false)) == [.start(Self.window, trigger: .attach)])
    }

    // MARK: - Leaving

    @Test func aDroppedViewerLeavesTheCaptureRunningForAWhile() {
        var mac = Mac.capturing(Self.window)
        #expect(mac.on(.viewersLeft(keepsCapturing: true)) == [.linger(token: 1)])
        #expect(mac.life.state == .capturing(Self.window))
        #expect(mac.on(.lingerOver(token: 1)) == [.endFirstFrameWatch, .stop])
    }

    @Test func aViewerBackInTimeKeepsTheCaptureFromStopping() {
        var mac = Mac.capturing(Self.display)
        mac.on(.viewersLeft(keepsCapturing: true))
        mac.on(.viewerAttached(mustRestart: false))
        #expect(mac.on(.lingerOver(token: 1)).isEmpty)
        #expect(mac.life.state == .capturing(Self.display))
    }

    /// The next client was shown the source of the one before it.
    @Test func aChoiceLeavesWithItsViewer() {
        var mac = Mac.capturing(Self.window)
        mac.on(.viewersLeft(keepsCapturing: true))
        #expect(mac.on(.viewerAttached(mustRestart: false)) == [.awaitChoice(token: 2)])
        #expect(mac.on(.choiceTimeOver(token: 2)) == [.start(Self.display, trigger: .attach)])
    }

    // MARK: - A start that fails

    @Test func aRefusedSwitchLeavesWhatRanRunning() {
        var mac = Mac.capturing(Self.display)
        mac.on(.switchAsked(Self.window))
        #expect(mac.on(.startRefused) == [.requestKeyframe])
        #expect(mac.life.state == .capturing(Self.display))
        #expect(mac.life.record.chosen == Self.display)
    }

    @Test func aRefusedFirstStartShowsTheMacsOwnChoice() {
        var mac = Mac()
        mac.on(.sourceNamed(Self.window))
        mac.on(.viewerAttached(mustRestart: false))
        #expect(mac.on(.startRefused) == [.start(Self.display, trigger: .fallback)])
    }

    @Test func aSwitchThatTookThePictureDownPutsTheOldSourceBack() {
        var mac = Mac.capturing(Self.app)
        mac.on(.switchAsked(Self.window))
        let effects = mac.on(.startFailed(pipelineHoldsSource: false, sourceGone: false))
        #expect(effects == [.sourceChanged(nil), .start(Self.app, trigger: .fallback)])
    }

    @Test func aFailedReplacementIsNotReplacedInItsTurn() {
        var mac = Mac.capturing(Self.app)
        mac.on(.switchAsked(Self.window))
        mac.on(.startFailed(pipelineHoldsSource: false, sourceGone: false))
        #expect(mac.on(.startFailed(pipelineHoldsSource: false, sourceGone: false)) == [.sourceChanged(nil)])
        #expect(mac.life.state == .down(rebuildScheduled: false))
    }

    // MARK: - Recovery

    @Test func aStreamThatDiedIsBuiltAgainAfterItsDelay() {
        var mac = Mac.capturing(Self.window)
        #expect(mac.on(.captureBroke(.streamStopped(code: 1))) == [.endFirstFrameWatch, .scheduleRebuild(after: 1, token: 1)])
        #expect(mac.life.state == .down(rebuildScheduled: true))
        #expect(mac.on(.rebuildDue(token: 1)) == [.start(Self.window, trigger: .rebuild)])
        let report = CaptureRecoveryBudget.report(for: .streamStopped(code: 1))
        #expect(mac.on(.started).last == .rebuilt(report))
    }

    @Test func aRebuildThatFailsIsTriedAgainLater() {
        var mac = Mac.capturing(Self.display)
        mac.on(.captureBroke(.encoderFailed))
        mac.on(.rebuildDue(token: 1))
        let effects = mac.on(.startFailed(pipelineHoldsSource: false, sourceGone: false))
        #expect(effects.last == .scheduleRebuild(after: 2, token: 2))
        #expect(mac.life.state == .down(rebuildScheduled: true))
    }

    @Test func aRebuildOfAWindowThatClosedEndsWithTheMacsOwnChoiceAndNoMoreRetries() {
        var mac = Mac.capturing(Self.window)
        mac.on(.captureBroke(.streamStopped(code: 1)))
        mac.on(.rebuildDue(token: 1))
        #expect(mac.on(.startFailed(pipelineHoldsSource: false, sourceGone: true)).last == .start(Self.display, trigger: .fallback))
        mac.on(.started)
        #expect(mac.life.state == .awaitingFirstFrame(Self.display))
        #expect(mac.on(.rebuildDue(token: 1)).isEmpty)
    }

    /// The attach takes the rebuild's place. The record still names the source whose encoder died, and a keyframe asked of it never comes.
    @Test func aViewerAttachingToADeadEncoderHasTheCaptureStartedNow() {
        var mac = Mac.capturing(Self.window)
        mac.on(.captureBroke(.encoderFailed))
        #expect(mac.on(.viewerAttached(mustRestart: false)) == [.start(Self.window, trigger: .attach)])
        #expect(mac.on(.rebuildDue(token: 1)).isEmpty)
    }

    @Test func whatCannotBeBuiltAgainIsGivenUpAndAFrameTakesThatBack() {
        var mac = Mac.capturing(Self.display)
        let denied = CaptureRecoveryBudget.Cause.streamStopped(code: CaptureRecoveryBudget.permissionDeniedCode)
        #expect(mac.on(.captureBroke(denied)) == [.endFirstFrameWatch, .gaveUp(attempts: 0)])
        #expect(mac.life.state == .down(rebuildScheduled: false))
        mac.on(.switchAsked(Self.window))
        mac.on(.started)
        #expect(mac.on(.frameDelivered) == [.endFirstFrameWatch, .restored])
    }

    @Test func aDisplayChangeThatLeftTheStreamRunningChangesNothing() {
        var mac = Mac.capturing(Self.display)
        #expect(mac.on(.captureBroke(.displaysChanged)).isEmpty)
        #expect(mac.life.state == .capturing(Self.display))
    }

    @Test func aWakeWithNobodyWatchingBuildsNothingButTrustsNothingEither() {
        var mac = Mac.capturing(Self.display)
        mac.on(.viewersLeft(keepsCapturing: true))
        #expect(mac.on(.captureBroke(.wokeFromSleep)).isEmpty)
        mac.on(.sourceNamed(Self.display))
        #expect(mac.on(.viewerAttached(mustRestart: false)) == [.start(Self.display, trigger: .attach)])
    }

    // MARK: - The end

    @Test func aShutDownStopsTheCaptureAndNothingScheduledRunsAfterIt() {
        var mac = Mac.capturing(Self.window)
        mac.on(.captureBroke(.streamStopped(code: 1)))
        #expect(mac.on(.shutDown) == [.endFirstFrameWatch, .stop])
        mac.on(.stopped)
        #expect(mac.on(.rebuildDue(token: 1)).isEmpty)
        #expect(mac.life.state == .idle)
        #expect(mac.life.record == CaptureRecord())
    }
}
