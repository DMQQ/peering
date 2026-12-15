import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

struct CaptureRecordTests {
    private let mainDisplay = CaptureSource.display(1)
    private let benq = CaptureSource.display(2)
    private let chrome = CaptureSource.window(4_242)

    @Test func anAttachCapturesTheChoiceAndOtherwiseTheDefault() {
        var record = CaptureRecord()
        #expect(record.attachTarget(default: mainDisplay) == mainDisplay)
        record.choose(chrome)
        #expect(record.attachTarget(default: mainDisplay) == chrome)
    }

    @Test func aRebuildPrefersTheChoiceThenWhatWasLiveThenTheDefault() {
        var record = CaptureRecord()
        #expect(record.rebuildTarget(default: mainDisplay) == mainDisplay)
        record.started(benq)
        #expect(record.rebuildTarget(default: mainDisplay) == benq)
        record.choose(chrome)
        #expect(record.rebuildTarget(default: mainDisplay) == chrome)
    }

    @Test func aLostCaptureIsNoLongerLive() {
        var record = CaptureRecord()
        record.started(benq)
        record.lost()
        #expect(record.isLive == false)
        #expect(record.startDecision(for: benq, pipelineHolds: nil, formatMatches: true) == .start)
    }

    /// The pipeline alone cannot say this: a dead stream leaves its source held until the next stop, and taking that as running left the phone without a picture.
    @Test func aStreamThatDiedIsStartedAgainThoughThePipelineStillHoldsIt() {
        var record = CaptureRecord()
        record.started(chrome)
        record.lost()
        #expect(record.startDecision(for: chrome, pipelineHolds: chrome, formatMatches: true) == .start)
    }

    @Test func aFailedSwitchAfterTheOldStreamDiedFallsBackToTheDefaultRatherThanTheDeadSource() {
        var record = CaptureRecord()
        record.started(chrome)
        record.lost()
        record.choose(benq)
        let replacement = record.startFailed(benq, trigger: .sourceSwitch, pipelineHoldsSource: false, default: mainDisplay)
        #expect(replacement == mainDisplay)
    }

    @Test func aFailedSwitchThatTookTheOldCaptureDownFallsBackToIt() {
        var record = CaptureRecord()
        record.started(benq)
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .sourceSwitch, pipelineHoldsSource: false, default: mainDisplay)
        #expect(replacement == benq)
        #expect(record.chosen == benq)
        #expect(record.isLive == false)
    }

    @Test func aFailedSwitchThatLeftTheOldCaptureRunningOnlyForgetsTheChoice() {
        var record = CaptureRecord()
        record.started(benq)
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .sourceSwitch, pipelineHoldsSource: true, default: mainDisplay)
        #expect(replacement == nil)
        #expect(record.live == benq)
        #expect(record.chosen == benq)
    }

    @Test func aRestoredSourceThatFailsWithNothingBeforeItFallsBackToTheDefault() {
        var record = CaptureRecord()
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .sourceSwitch, pipelineHoldsSource: false, default: mainDisplay)
        #expect(replacement == mainDisplay)
        #expect(record.hasChoice == false)
    }

    @Test func aStaleRecordOfTheFailedSourceIsNotOfferedAsItsOwnReplacement() {
        var record = CaptureRecord()
        record.started(chrome)
        let replacement = record.startFailed(chrome, trigger: .sourceSwitch, pipelineHoldsSource: false, default: mainDisplay)
        #expect(replacement == mainDisplay)
        #expect(record.isLive == false)
    }

    @Test func theDefaultFailingOffersNoReplacementSoNothingLoops() {
        var record = CaptureRecord()
        let replacement = record.startFailed(mainDisplay, trigger: .sourceSwitch, pipelineHoldsSource: false, default: mainDisplay)
        #expect(replacement == nil)
    }

    @Test func aFailureOfAnotherSourceLeavesTheClientsChoiceAlone() {
        var record = CaptureRecord()
        record.started(benq)
        record.choose(chrome)
        _ = record.startFailed(mainDisplay, trigger: .sourceSwitch, pipelineHoldsSource: false, default: mainDisplay)
        #expect(record.chosen == chrome)
    }

    @Test func aFailedRebuildKeepsTheChoiceForItsRetriesAndOffersNoReplacement() {
        var record = CaptureRecord()
        record.choose(chrome)
        record.started(chrome)
        let replacement = record.startFailed(chrome, trigger: .rebuild, pipelineHoldsSource: false, default: mainDisplay)
        #expect(replacement == nil)
        #expect(record.chosen == chrome)
        #expect(record.isLive == false)
    }

    @Test func aFailedFallbackDoesNotChainIntoAnother() {
        var record = CaptureRecord()
        let replacement = record.startFailed(benq, trigger: .fallback, pipelineHoldsSource: false, default: mainDisplay)
        #expect(replacement == nil)
    }

    @Test func aFailedAttachOfARestoredWindowFallsBackToTheDefaultDisplay() {
        var record = CaptureRecord()
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .attach, pipelineHoldsSource: false, default: mainDisplay)
        #expect(replacement == mainDisplay)
    }

    @Test func onlyAStartAClientAskedForGetsAReplacement() {
        #expect(CaptureTrigger.attach.startsReplacementOnFailure)
        #expect(CaptureTrigger.sourceSwitch.startsReplacementOnFailure)
        #expect(CaptureTrigger.rebuild.startsReplacementOnFailure == false)
        #expect(CaptureTrigger.fallback.startsReplacementOnFailure == false)
    }

    @Test func resetForgetsBothTheChoiceAndTheLiveSource() {
        var record = CaptureRecord()
        record.choose(chrome)
        record.started(chrome)
        record.reset()
        #expect(record == CaptureRecord())
    }

    @Test func aRebuildOfAWindowThatClosedFallsBackToTheDefaultAndForgetsTheWindow() {
        var record = CaptureRecord()
        record.choose(chrome)
        record.started(chrome)
        record.lost()
        let replacement = record.startFailed(chrome, trigger: .rebuild, pipelineHoldsSource: false, sourceGone: true, default: mainDisplay)
        #expect(replacement == mainDisplay)
        #expect(record.chosen == nil)
    }

    @Test func aRebuildThatFailedForAnotherReasonKeepsRetryingTheSameSource() {
        var record = CaptureRecord()
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .rebuild, pipelineHoldsSource: false, sourceGone: false, default: mainDisplay)
        #expect(replacement == nil)
        #expect(record.chosen == chrome)
    }

    @Test func aRebuildOfADisplayThatWentIsLeftToItsOwnNotice() {
        var record = CaptureRecord()
        record.choose(benq)
        let replacement = record.startFailed(benq, trigger: .rebuild, pipelineHoldsSource: false, sourceGone: true, default: mainDisplay)
        #expect(replacement == nil)
        #expect(record.chosen == benq)
    }
}
