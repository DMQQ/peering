import Testing

@testable import PeeringKit

@Suite("A busy Mac gets a lower frame rate")
struct HostLoadTests {
    @Test func aMacOnItsChargerIsNotCapped() {
        #expect(HostLoadPolicy.framesPerSecondCap(.init()) == nil)
        #expect(HostLoadPolicy.framesPerSecondCap(.init(thermal: .fair)) == nil)
    }

    @Test func batteryAndLowPowerModeCapAtThirty() {
        #expect(HostLoadPolicy.framesPerSecondCap(.init(onBattery: true)) == 30)
        #expect(HostLoadPolicy.framesPerSecondCap(.init(lowPowerMode: true)) == 30)
    }

    @Test func aHotMacIsSlowedAndACriticalOneMore() {
        #expect(HostLoadPolicy.framesPerSecondCap(.init(thermal: .serious)) == 30)
        #expect(HostLoadPolicy.framesPerSecondCap(.init(thermal: .critical)) == 24)
        #expect(HostLoadPolicy.framesPerSecondCap(.init(thermal: .critical, onBattery: true)) == 24)
    }

    @Test func theTighterLimitWinsAndNilIsNoLimit() {
        #expect(HostLoadPolicy.tighter(60, 30) == 30)
        #expect(HostLoadPolicy.tighter(nil, 30) == 30)
        #expect(HostLoadPolicy.tighter(45, nil) == 45)
        #expect(HostLoadPolicy.tighter(nil, nil) == nil)
    }

    @Test func anEncoderThatIsMerelyDeepIsNotStrained() {
        var governor = EncodeLoadGovernor()
        for _ in 0..<10 { #expect(governor.observe(averageEncodeMilliseconds: 12, framesPerSecond: 120) == nil) }
        #expect(governor.framesPerSecondCap == nil)
    }

    @Test func oneSlowSecondDoesNotStepDownButTwoDo() {
        var governor = EncodeLoadGovernor()
        #expect(governor.observe(averageEncodeMilliseconds: 30, framesPerSecond: 60) == nil)
        #expect(governor.observe(averageEncodeMilliseconds: 30, framesPerSecond: 60) == .some(45))
        #expect(governor.framesPerSecondCap == 45)
    }

    @Test func aSteadyStrainKeepsSteppingDownToTheFloor() {
        var governor = EncodeLoadGovernor()
        var caps: [Int] = []
        for _ in 0..<12 {
            let rate = governor.framesPerSecondCap ?? 60
            if let change = governor.observe(averageEncodeMilliseconds: EncodeLoadGovernor.budgetMilliseconds(framesPerSecond: rate), framesPerSecond: rate), let cap = change { caps.append(cap) }
        }
        #expect(caps == [45, 30, 24])
    }

    @Test func aCalmSpellStepsBackUpAndClearsTheCapAtTheTop() {
        var governor = EncodeLoadGovernor()
        _ = governor.observe(averageEncodeMilliseconds: 30, framesPerSecond: 60)
        _ = governor.observe(averageEncodeMilliseconds: 30, framesPerSecond: 60)
        var result: Int??
        for _ in 0..<EncodeLoadGovernor.calmSamplesToStepUp {
            result = governor.observe(averageEncodeMilliseconds: 3, framesPerSecond: 45)
        }
        #expect(result == .some(nil))
        #expect(governor.framesPerSecondCap == nil)
    }

    @Test func aMiddlingReadingChangesNothing() {
        var governor = EncodeLoadGovernor()
        _ = governor.observe(averageEncodeMilliseconds: 30, framesPerSecond: 60)
        _ = governor.observe(averageEncodeMilliseconds: 30, framesPerSecond: 60)
        for _ in 0..<20 { #expect(governor.observe(averageEncodeMilliseconds: 17, framesPerSecond: 45) == nil) }
        #expect(governor.framesPerSecondCap == 45)
    }
}

@Suite("Encode timings are summed and read once")
struct EncodeTimingsTests {
    @Test func nothingRecordedGivesNoSummary() {
        var timings = EncodeTimings()
        #expect(timings.drain() == nil)
    }

    @Test func aReadingSummarisesAndStartsOver() {
        var timings = EncodeTimings()
        timings.record(milliseconds: 4)
        timings.record(milliseconds: 12)
        #expect(timings.drain() == .init(frames: 2, averageMilliseconds: 8, maximumMilliseconds: 12))
        #expect(timings.drain() == nil)
    }
}
