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

    @Test func aRebuildPrefersTheChoiceThenWhatRanThenTheDefault() {
        var record = CaptureRecord()
        #expect(record.rebuildTarget(default: mainDisplay) == mainDisplay)
        record.started(benq)
        #expect(record.rebuildTarget(default: mainDisplay) == benq)
        record.choose(chrome)
        #expect(record.rebuildTarget(default: mainDisplay) == chrome)
    }

    @Test func aLostCaptureIsNoLongerRecordedAsRunning() {
        var record = CaptureRecord()
        record.started(benq)
        record.lost()
        #expect(record.isRunning == false)
        #expect(record.startDecision(for: benq, pipelineHolds: nil, formatMatches: true) == .start)
    }

    @Test func aFailedSwitchThatTookTheOldCaptureDownFallsBackToIt() {
        var record = CaptureRecord()
        record.started(benq)
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .sourceSwitch, pipelineCapturing: false, default: mainDisplay)
        #expect(replacement == benq)
        #expect(record.chosen == benq)
        #expect(record.isRunning == false)
    }

    @Test func aFailedSwitchThatLeftTheOldCaptureRunningOnlyForgetsTheChoice() {
        var record = CaptureRecord()
        record.started(benq)
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .sourceSwitch, pipelineCapturing: true, default: mainDisplay)
        #expect(replacement == nil)
        #expect(record.running == benq)
        #expect(record.chosen == benq)
    }

    @Test func aRestoredSourceThatFailsWithNothingBeforeItFallsBackToTheDefault() {
        var record = CaptureRecord()
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .sourceSwitch, pipelineCapturing: false, default: mainDisplay)
        #expect(replacement == mainDisplay)
        #expect(record.hasChoice == false)
    }

    @Test func aStaleRecordOfTheFailedSourceIsNotOfferedAsItsOwnReplacement() {
        var record = CaptureRecord()
        record.started(chrome)
        let replacement = record.startFailed(chrome, trigger: .sourceSwitch, pipelineCapturing: false, default: mainDisplay)
        #expect(replacement == mainDisplay)
        #expect(record.isRunning == false)
    }

    @Test func theDefaultFailingOffersNoReplacementSoNothingLoops() {
        var record = CaptureRecord()
        let replacement = record.startFailed(mainDisplay, trigger: .sourceSwitch, pipelineCapturing: false, default: mainDisplay)
        #expect(replacement == nil)
    }

    @Test func aFailureOfAnotherSourceLeavesTheClientsChoiceAlone() {
        var record = CaptureRecord()
        record.started(benq)
        record.choose(chrome)
        _ = record.startFailed(mainDisplay, trigger: .sourceSwitch, pipelineCapturing: false, default: mainDisplay)
        #expect(record.chosen == chrome)
    }

    @Test func aFailedRebuildKeepsTheChoiceForItsRetriesAndOffersNoReplacement() {
        var record = CaptureRecord()
        record.choose(chrome)
        record.started(chrome)
        let replacement = record.startFailed(chrome, trigger: .rebuild, pipelineCapturing: false, default: mainDisplay)
        #expect(replacement == nil)
        #expect(record.chosen == chrome)
        #expect(record.isRunning == false)
    }

    @Test func aFailedFallbackDoesNotChainIntoAnother() {
        var record = CaptureRecord()
        let replacement = record.startFailed(benq, trigger: .fallback, pipelineCapturing: false, default: mainDisplay)
        #expect(replacement == nil)
    }

    @Test func aFailedAttachOfARestoredWindowFallsBackToTheDefaultDisplay() {
        var record = CaptureRecord()
        record.choose(chrome)
        let replacement = record.startFailed(chrome, trigger: .attach, pipelineCapturing: false, default: mainDisplay)
        #expect(replacement == mainDisplay)
    }

    @Test func onlyAStartAClientAskedForGetsAReplacement() {
        #expect(HostVideoEvent.Trigger.attach.startsReplacementOnFailure)
        #expect(HostVideoEvent.Trigger.sourceSwitch.startsReplacementOnFailure)
        #expect(HostVideoEvent.Trigger.rebuild.startsReplacementOnFailure == false)
        #expect(HostVideoEvent.Trigger.fallback.startsReplacementOnFailure == false)
    }

    @Test func resetForgetsBothTheChoiceAndTheRunningSource() {
        var record = CaptureRecord()
        record.choose(chrome)
        record.started(chrome)
        record.reset()
        #expect(record == CaptureRecord())
    }
}
