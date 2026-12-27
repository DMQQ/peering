import Testing

@testable import PeeringKit

struct PrivacyModeTests {
    private static func on() -> PrivacyMode {
        var mode = PrivacyMode()
        _ = mode.turnOn()
        return mode
    }

    // MARK: - On

    @Test func turningOnWatchesTheDisplaysBeforeAnythingIsCovered() {
        var mode = PrivacyMode()
        #expect(mode.turnOn() == [.countChange, .watchDisplays, .markOn, .cover])
        #expect(mode.isOn)
    }

    @Test func turningOnWhileOnDoesNothing() {
        var mode = Self.on()
        #expect(mode.turnOn().isEmpty)
        #expect(mode.isOn)
    }

    // MARK: - A display change

    @Test func aDisplayChangeWhileOnCoversFromTheNewList() {
        #expect(Self.on().displaysChanged() == [.cover])
    }

    @Test func aDisplayChangeWhileOffCoversNothing() {
        #expect(PrivacyMode().displaysChanged().isEmpty)
        var mode = Self.on()
        _ = mode.turnOff(counted: true)
        #expect(mode.displaysChanged().isEmpty)
    }

    // MARK: - Off

    @Test func turningOffStopsWatchingThenRestoresBrightnessThenLiftsTheCurtain() {
        var mode = Self.on()
        #expect(mode.turnOff(counted: true) == [.countChange, .stopWatchingDisplays, .restoreBrightness, .liftCurtain, .sayRestored])
        #expect(!mode.isOn)
    }

    @Test func anOffTheHostDoesItselfIsNotCountedAsAChoice() {
        var mode = Self.on()
        #expect(mode.turnOff(counted: false) == [.stopWatchingDisplays, .restoreBrightness, .liftCurtain, .sayRestored])
    }

    @Test func turningOffWhileOffOnlyRepairsBrightness() {
        var mode = PrivacyMode()
        #expect(mode.turnOff(counted: true) == [.restoreBrightness])
        #expect(mode.turnOff(counted: false) == [.restoreBrightness])
    }

    // MARK: - A restore that fails

    @Test func nothingIsOwedBeforePrivacyWasEverOn() {
        #expect(PrivacyMode().isTakenBack)
    }

    @Test func privacyThatIsOnIsNotTakenBack() {
        #expect(!Self.on().isTakenBack)
    }

    @Test func aDisplayThatRefusedItsBrightnessLeavesPrivacyOwed() {
        var mode = Self.on()
        _ = mode.turnOff(counted: false)
        mode.brightnessRestored(leavingDimmed: 1)
        #expect(!mode.isOn)
        #expect(!mode.isTakenBack)
    }

    @Test func theNextEndingTriesTheBrightnessAgainAndOwesNothingOnceItHolds() {
        var mode = Self.on()
        _ = mode.turnOff(counted: false)
        mode.brightnessRestored(leavingDimmed: 1)
        #expect(mode.turnOff(counted: false) == [.restoreBrightness])
        mode.brightnessRestored(leavingDimmed: 0)
        #expect(mode.isTakenBack)
    }

    // MARK: - Which displays take a curtain

    @Test func aDisplayThatWasDimmedTakesNoCurtain() {
        #expect(PrivacyMode.displaysToCurtain(active: [1, 2, 3], dimmed: [2], madeHere: []) == [1, 3])
    }

    @Test func aDisplayThisHostMadeIsNeverCurtained() {
        #expect(PrivacyMode.displaysToCurtain(active: [1, 7, 3], dimmed: [], madeHere: [7]) == [1, 3])
    }

    @Test func everyDisplayDimmedLeavesNothingToCurtain() {
        #expect(PrivacyMode.displaysToCurtain(active: [1, 2], dimmed: [1, 2], madeHere: []).isEmpty)
    }
}
