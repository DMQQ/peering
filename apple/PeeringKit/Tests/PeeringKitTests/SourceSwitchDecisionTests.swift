import RemoteCore
import Testing

@testable import PeeringKit

@Suite("A request for a source is decided before the running capture is touched")
struct SourceSwitchDecisionTests {
    private let mainDisplay = CaptureSource.display(1)
    private let benq = CaptureSource.display(2)
    private let chrome = CaptureSource.application(4_242)
    private let closedWindow = CaptureSource.window(77)

    private func capturing(_ source: CaptureSource) -> CaptureRecord {
        var record = CaptureRecord()
        record.started(source)
        return record
    }

    @Test func aSourceThatCanBeCapturedIsSwitchedTo() {
        let record = capturing(mainDisplay)
        let decision = record.switchDecision(for: chrome, capturability: .capturable, pipelineHolds: mainDisplay, default: mainDisplay)
        #expect(decision == .switchNow)
    }

    @Test func aSourceOnlyAStartCanJudgeIsTried() {
        let record = capturing(mainDisplay)
        let decision = record.switchDecision(for: chrome, capturability: .unknown, pipelineHolds: mainDisplay, default: mainDisplay)
        #expect(decision == .switchNow)
    }

    @Test func theRunningCaptureIsNotStoppedByARefusedSwitch() {
        var record = capturing(benq)
        record.choose(chrome)

        let decision = record.switchDecision(for: chrome, capturability: .notCapturable, pipelineHolds: benq, default: mainDisplay)
        #expect(decision == .refuse(keeping: benq))

        record.refused(chrome)
        #expect(record.live == benq)
        #expect(record.chosen == benq)
        #expect(record.startDecision(for: benq, pipelineHolds: benq, formatMatches: true) == .alreadyCapturing)
    }

    @Test func aWindowThatClosedIsRefusedLikeAnApplicationWithoutOne() {
        let record = capturing(mainDisplay)
        let decision = record.switchDecision(for: closedWindow, capturability: .notCapturable, pipelineHolds: mainDisplay, default: mainDisplay)
        #expect(decision == .refuse(keeping: mainDisplay))
    }

    @Test func aDisplayThatWentIsRefusedWhileAnotherIsShown() {
        let record = capturing(mainDisplay)
        let decision = record.switchDecision(for: benq, capturability: .notCapturable, pipelineHolds: mainDisplay, default: mainDisplay)
        #expect(decision == .refuse(keeping: mainDisplay))
    }

    @Test func aResumeSourceThatHasGoneGivesTheDisplayWithNoFailedStart() {
        var record = CaptureRecord()
        record.choose(chrome)
        let asked = record.attachTarget(default: mainDisplay)

        let decision = record.switchDecision(for: asked, capturability: .notCapturable, pipelineHolds: nil, default: mainDisplay)
        #expect(decision == .fallBack(to: mainDisplay))

        record.refused(asked)
        #expect(record.hasChoice == false)
        #expect(record.attachTarget(default: mainDisplay) == mainDisplay)
        #expect(record.isLive == false)
    }

    @Test func theFallbackHappensOnce() {
        var record = CaptureRecord()
        record.choose(chrome)
        let first = record.switchDecision(for: chrome, capturability: .notCapturable, pipelineHolds: nil, default: mainDisplay)
        record.refused(chrome)
        record.started(mainDisplay)
        #expect(first == .fallBack(to: mainDisplay))

        record.choose(chrome)
        let second = record.switchDecision(for: chrome, capturability: .notCapturable, pipelineHolds: mainDisplay, default: mainDisplay)
        record.refused(chrome)
        #expect(second == .refuse(keeping: mainDisplay))

        let nextAttach = record.attachTarget(default: mainDisplay)
        #expect(nextAttach == mainDisplay)
        #expect(record.startDecision(for: nextAttach, pipelineHolds: mainDisplay, formatMatches: true) == .alreadyCapturing)
    }

    /// The record still names it, but a stream that died or a start that tore it down left nothing to keep.
    @Test func aCaptureThePipelineNoLongerHoldsIsNotKept() {
        let record = capturing(benq)
        let decision = record.switchDecision(for: chrome, capturability: .notCapturable, pipelineHolds: nil, default: mainDisplay)
        #expect(decision == .fallBack(to: mainDisplay))
    }

    /// Rebuilding it for another format is a start, and a start of a source that has gone fails.
    @Test func theRunningSourceThatHasGoneIsNotKeptForItself() {
        let record = capturing(closedWindow)
        let decision = record.switchDecision(for: closedWindow, capturability: .notCapturable, pipelineHolds: closedWindow, default: mainDisplay)
        #expect(decision == .fallBack(to: mainDisplay))
    }

    @Test func theDefaultIsTriedWhenThereIsNothingElseToShow() {
        let record = CaptureRecord()
        let decision = record.switchDecision(for: mainDisplay, capturability: .notCapturable, pipelineHolds: nil, default: mainDisplay)
        #expect(decision == .switchNow)
    }

    @Test func refusingASourceThatWasNotTheChoiceLeavesTheChoice() {
        var record = capturing(mainDisplay)
        record.choose(benq)
        record.refused(chrome)
        #expect(record.chosen == benq)
    }
}
