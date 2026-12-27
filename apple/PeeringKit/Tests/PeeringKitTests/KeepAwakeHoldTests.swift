import RemoteCore
import Testing

@testable import PeeringKit

struct KeepAwakeHoldTests {
    // MARK: - Held, or switched on and let go

    @Test func aSwitchThatIsOnAndInForceHoldsTheMac() {
        #expect(KeepAwakeHold.isHolding(inForce: true, keepsAwake: true, runsWithLidClosed: false))
        #expect(KeepAwakeHold.isHolding(inForce: true, keepsAwake: false, runsWithLidClosed: true))
    }

    @Test func nothingIsHeldWithBothSwitchesOffOrOutsideTheSchedule() {
        #expect(!KeepAwakeHold.isHolding(inForce: true, keepsAwake: false, runsWithLidClosed: false))
        #expect(!KeepAwakeHold.isHolding(inForce: false, keepsAwake: true, runsWithLidClosed: true))
    }

    @Test func aSwitchThatIsOnWhileNothingIsInForceIsWithheld() {
        #expect(KeepAwakeHold.isWithheld(inForce: false, keepsAwake: true, runsWithLidClosed: false))
        #expect(KeepAwakeHold.isWithheld(inForce: false, keepsAwake: false, runsWithLidClosed: true))
    }

    @Test func nothingIsWithheldWhileInForceOrWithBothSwitchesOff() {
        #expect(!KeepAwakeHold.isWithheld(inForce: true, keepsAwake: true, runsWithLidClosed: true))
        #expect(!KeepAwakeHold.isWithheld(inForce: false, keepsAwake: false, runsWithLidClosed: false))
    }

    // MARK: - What the schedule does to the machine setting

    private func change(
        inForce: Bool, runsWithLidClosed: Bool = true, ruleInstalled: Bool? = true,
        state: LidCloseSleep.SleepDisabledState?, claimHeld: Bool
    ) -> Bool? {
        KeepAwakeHold.sleepDisabledChange(
            inForce: inForce, runsWithLidClosed: runsWithLidClosed, ruleInstalled: ruleInstalled, state: state, claimHeld: claimHeld
        )
    }

    @Test func theScheduleTurnsTheSettingOnWhenItsWindowOpens() {
        #expect(change(inForce: true, state: .off, claimHeld: false) == true)
    }

    @Test func theScheduleTurnsOffTheSettingThisAppTurnedOn() {
        #expect(change(inForce: false, state: .on, claimHeld: true) == false)
    }

    /// The switch can be on over a setting found on and left as found.
    @Test func theScheduleNeverTurnsOffASettingSomebodyElseLeftOn() {
        #expect(change(inForce: false, state: .on, claimHeld: false) == nil)
    }

    @Test func theScheduleRunsNoCommandWhenTheMacIsAlreadyWhereItShouldBe() {
        #expect(change(inForce: true, state: .on, claimHeld: true) == nil)
        #expect(change(inForce: false, state: .off, claimHeld: true) == nil)
    }

    /// Without the rule the command needs a password, and a dialog raised on a clock has nobody at the machine to answer it.
    @Test func theScheduleLeavesTheSettingAloneWithoutTheSilentRule() {
        #expect(change(inForce: true, ruleInstalled: false, state: .off, claimHeld: false) == nil)
        #expect(change(inForce: true, ruleInstalled: nil, state: .off, claimHeld: false) == nil)
        #expect(change(inForce: false, ruleInstalled: nil, state: .on, claimHeld: true) == nil)
    }

    @Test func theScheduleLeavesTheSettingAloneWithTheLidCloseSwitchOff() {
        #expect(change(inForce: true, runsWithLidClosed: false, state: .off, claimHeld: false) == nil)
        #expect(change(inForce: false, runsWithLidClosed: false, state: .on, claimHeld: true) == nil)
    }

    /// A reading not taken yet, or one that failed, is not the target either way.
    @Test func aReadingThatIsNotKnownIsMovedToWhereTheScheduleWantsIt() {
        #expect(change(inForce: true, state: nil, claimHeld: false) == true)
        #expect(change(inForce: true, state: .unknown, claimHeld: false) == true)
        #expect(change(inForce: false, state: .unknown, claimHeld: true) == false)
    }
}
