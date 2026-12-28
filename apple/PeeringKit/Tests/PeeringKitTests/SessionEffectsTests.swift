import Testing

@testable import PeeringKit

struct SessionEffectsTests {
    private static let everything = Set(SessionEffect.allCases)

    /// What a connected phone has on, in the order it is undone.
    private static let ofTheSession: [SessionEffect] = [
        .largerText, .screenWatch, .inputWatchers, .sourceThumbnails, .heldInput,
        .displaySleepAssertion, .privacyMode, .captureSourceCount, .virtualDisplays,
    ]

    /// What only a quit undoes by name, in the order it is undone.
    private static let ofTheProcess: [SessionEffect] = [
        .routineScheduler, .agentProcesses, .agentIdleSleepAssertion, .terminalShells, .sleepDisabledClaim, .connections,
    ]

    private func position(_ effect: SessionEffect, for reason: SessionEffects.EndReason) -> Int? {
        SessionEffects(on: Self.everything).toUndo(for: reason).firstIndex(of: effect)
    }

    // MARK: - What each reason undoes, and in what order

    @Test func theLastClientLeavingUndoesWhatWasOnForThePhonesAndNothingOfTheProcess() {
        let effects = SessionEffects(on: Self.everything)
        #expect(effects.toUndo(for: .lastClientLeft) == Self.ofTheSession)
    }

    @Test func aStopUndoesWhatTheLastClientLeavingDoes() {
        let effects = SessionEffects(on: Self.everything)
        #expect(effects.toUndo(for: .hostStopped) == Self.ofTheSession)
    }

    @Test func aQuitUndoesEverythingWithTheProcessWidePartFirst() {
        let effects = SessionEffects(on: Self.everything)
        #expect(effects.toUndo(for: .quit) == Self.ofTheProcess + Self.ofTheSession)
    }

    @Test func everyEffectIsUndoneByAQuit() {
        #expect(Set(SessionEffects(on: Self.everything).toUndo(for: .quit)) == Self.everything)
        #expect(Self.ofTheProcess.count + Self.ofTheSession.count == SessionEffect.allCases.count)
    }

    @Test func aQuitUndoesAllAStopDoesAndAStopAllTheLastClientLeavingDoes() {
        for effect in SessionEffect.allCases {
            let only = SessionEffects(on: [effect])
            let whenLeft = only.toUndo(for: .lastClientLeft)
            let whenStopped = only.toUndo(for: .hostStopped)
            let whenQuit = only.toUndo(for: .quit)
            #expect(Set(whenLeft).isSubset(of: whenStopped), "\(effect) is undone when the last client leaves but not on Stop")
            #expect(Set(whenStopped).isSubset(of: whenQuit), "\(effect) is undone on Stop but not at quit")
        }
    }

    @Test func noRoutineStartsACommandLineToolAfterTheToolsWereSignalled() throws {
        #expect(try #require(position(.routineScheduler, for: .quit)) < #require(position(.agentProcesses, for: .quit)))
    }

    @Test func theToolsAndShellsAreSignalledBeforeTheCloseThatWaits() throws {
        let close = try #require(position(.connections, for: .quit))
        #expect(try #require(position(.agentProcesses, for: .quit)) < close)
        #expect(try #require(position(.terminalShells, for: .quit)) < close)
    }

    @Test func theSleepSettingIsRestoredBeforeAnythingThatWaits() throws {
        let restore = try #require(position(.sleepDisabledClaim, for: .quit))
        #expect(restore < (try #require(position(.connections, for: .quit))))
        #expect(restore < (try #require(position(.virtualDisplays, for: .quit))))
    }

    @Test func theDisplaysGoLastWhateverTheReason() {
        for reason in SessionEffects.EndReason.allCases {
            #expect(SessionEffects(on: Self.everything).toUndo(for: reason).last == .virtualDisplays)
        }
    }

    @Test func aHeldKeyAndADarkPanelAreNotKeptWaitingBehindADisplayRemoval() throws {
        for reason in SessionEffects.EndReason.allCases {
            let displays = try #require(position(.virtualDisplays, for: reason))
            #expect(try #require(position(.heldInput, for: reason)) < displays)
            #expect(try #require(position(.privacyMode, for: reason)) < displays)
            #expect(try #require(position(.largerText, for: reason)) < displays)
        }
    }

    /// A chat's tool works on with no phone connected, so the hold on idle sleep is not the phones' to end.
    @Test func theAgentsHoldOnIdleSleepOutlivesThePhonesAndGoesAtQuit() {
        let effects = SessionEffects(on: [.agentIdleSleepAssertion])
        #expect(effects.toUndo(for: .lastClientLeft).isEmpty)
        #expect(effects.toUndo(for: .hostStopped).isEmpty)
        #expect(effects.toUndo(for: .quit) == [.agentIdleSleepAssertion, .heldInput])
    }

    @Test func theHoldOnIdleSleepIsLetGoAfterTheToolsItIsForWereSignalled() throws {
        #expect(try #require(position(.agentProcesses, for: .quit)) < #require(position(.agentIdleSleepAssertion, for: .quit)))
    }

    // MARK: - What a run before this one left on

    /// A display left enlarged, a dimmed panel and the sleep setting are written to disk, so they are owed before any phone connects.
    @Test func whatAnEarlierRunLeftOnIsOwedFromLaunch() {
        #expect(SessionEffects.owedFromAnEarlierRun == [.sleepDisabledClaim, .largerText, .privacyMode])
    }

    @Test func whatAnEarlierRunLeftOnIsUndoneWithNobodyEverConnecting() {
        let effects = SessionEffects(on: SessionEffects.owedFromAnEarlierRun)
        #expect(effects.toUndo(for: .hostStopped) == [.largerText, .privacyMode])
        #expect(effects.toUndo(for: .quit) == [.sleepDisabledClaim, .largerText, .heldInput, .privacyMode])
    }

    // MARK: - Only what is on, and only once

    @Test func nothingIsUndoneWhenNothingWasTurnedOn() {
        #expect(SessionEffects().toUndo(for: .lastClientLeft).isEmpty)
        #expect(SessionEffects().toUndo(for: .hostStopped).isEmpty)
    }

    /// A phone's key goes down from the network queue as soon as its session is admitted. The connect that lists held input is delivered to the main actor after that, and a quit running first never sees it.
    @Test func aQuitLetsGoOfHeldInputTheHostHadNotYetHeardOf() {
        #expect(SessionEffects().toUndo(for: .quit) == [.heldInput])
    }

    @Test func heldInputNobodyListedIsLetGoInItsUsualPlaceAtQuit() {
        let effects = SessionEffects(on: [.connections, .privacyMode, .virtualDisplays])
        #expect(effects.toUndo(for: .quit) == [.connections, .heldInput, .privacyMode, .virtualDisplays])
    }

    @Test func anEffectThatWasNeverOnIsNotUndone() {
        var effects = SessionEffects()
        effects.turnOn([.privacyMode, .heldInput])
        #expect(effects.toUndo(for: .lastClientLeft) == [.heldInput, .privacyMode])
        #expect(effects.toUndo(for: .quit) == [.heldInput, .privacyMode])
    }

    @Test func anEffectTurnedOnTwiceIsUndoneOnce() {
        var effects = SessionEffects()
        effects.turnOn([.screenWatch])
        effects.turnOn([.screenWatch])
        #expect(effects.toUndo(for: .hostStopped) == [.screenWatch])
    }

    @Test func anEffectSaidToBeOffIsNotUndoneAgainForAnyReason() {
        var effects = SessionEffects(on: Self.everything)
        for effect in effects.toUndo(for: .lastClientLeft) { effects.turnedOff(effect) }
        #expect(effects.toUndo(for: .lastClientLeft).isEmpty)
        #expect(effects.toUndo(for: .hostStopped).isEmpty)
        #expect(effects.toUndo(for: .quit) == Self.ofTheProcess + [.heldInput])
        for effect in effects.toUndo(for: .quit) { effects.turnedOff(effect) }
        #expect(effects.toUndo(for: .quit) == [.heldInput])
        #expect(effects.on.isEmpty)
    }

    @Test func anUndoThatCouldNotFinishIsAskedForAgain() {
        var effects = SessionEffects(on: [.virtualDisplays, .screenWatch])
        effects.turnedOff(.screenWatch)
        #expect(effects.toUndo(for: .lastClientLeft) == [.virtualDisplays])
        #expect(effects.toUndo(for: .hostStopped) == [.virtualDisplays])
    }

    @Test func whatOnlyAQuitUndoesStaysOnThroughTheLastClientLeavingAndAStop() {
        var effects = SessionEffects(on: Self.everything)
        for reason in [SessionEffects.EndReason.lastClientLeft, .hostStopped] {
            for effect in effects.toUndo(for: reason) { effects.turnedOff(effect) }
        }
        #expect(effects.on == Set(Self.ofTheProcess))
    }

    @Test func anEffectTurnedOnAgainAfterItsUndoIsUndoneAgain() {
        var effects = SessionEffects(on: [.displaySleepAssertion])
        effects.turnedOff(.displaySleepAssertion)
        effects.turnOn([.displaySleepAssertion])
        #expect(effects.toUndo(for: .lastClientLeft) == [.displaySleepAssertion])
    }

    @Test func turningOffAnEffectThatIsNotOnChangesNothing() {
        var effects = SessionEffects(on: [.heldInput])
        effects.turnedOff(.privacyMode)
        #expect(effects.on == [.heldInput])
    }
}
